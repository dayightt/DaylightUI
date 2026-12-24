-- Boxes that open inside a dressed retail window (the new season notices, a
-- dialog over a list): the game's art goes, so each needs a background of its own.
local stub = require("stub")

local function skins(before)
    stub.Load({ game = "retail", skins = true, before = before })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    for _, addon in ipairs({ "Blizzard_PVPUI", "Blizzard_ChallengesUI", "Blizzard_Communities" }) do
        stub.FireEvent("ADDON_LOADED", addon)
    end
    return stub.skins
end

local function frame(kind, name, parent, w, h)
    local f = CreateFrame(kind, name, parent)
    f:SetSize(w or 300, h or 200)
    return f
end

local function tex(parent, key, art, file)
    local t = parent:CreateTexture(nil, "BACKGROUND")
    if file then t:SetTexture(art) else t:SetAtlas(art) end
    parent[key] = t
    return t
end

local function pass(SK)
    stub.RunOnUpdate(SK.Kit.quietPoller, 0.02); stub.RunTimers()
    for _ = 1, 10 do stub.RunOnUpdate(SK.Kit.walker, 0.02) end
    stub.RunTimers()
end

local function open(SK, f) f:Hide(); f:Show(); pass(SK) end

-- PVPSeasonChangesNoticeTemplate and MythicPlusSeasonChangesNoticeTemplate.
local function notice(parent, key)
    local n = frame("Frame", nil, parent, 570, 390)
    parent[key] = n
    n.parchment = { tex(n, "Background", "parchmentpopup-background"), tex(n, "TopLeftCorner", "parchmentpopup-topleft"),
        tex(n, "TopLeftFiligree", "parchmentpopup-filigree") }
    n:Hide()
    return n
end

local function covered(SK, n, what)
    local s = SK.Kit.ShellOf(n)
    T.truthy(s, what .. " has a background of its own")
    T.truthy(s.bg:IsShown() and s.bg:GetAlpha() > 0, what .. "'s background is drawn")
    return s
end

local function groupFinder()
    local pve = frame("Frame", "PVEFrame", UIParent, 560, 430); pve:Hide()
    local pvp = frame("Frame", "PVPUIFrame", pve)
    local queue = frame("Frame", "PVPQueueFrame", pvp)
    local keys = frame("Frame", "ChallengesFrame", pve)
    return pve, notice(queue, "NewSeasonPopup"), notice(keys, "SeasonChangeNoticeFrame"), queue
end

T.test("retail boxes: the new season notices cover the page under them", function()
    local pve, pvpNotice, keyNotice
    local SK = skins(function() pve, pvpNotice, keyNotice = groupFinder() end)
    open(SK, pve)
    for what, n in pairs({ ["the PvP notice"] = pvpNotice, ["the Mythic+ notice"] = keyNotice }) do
        n:Show(); pass(SK)
        for _, t in ipairs(n.parchment) do T.eq(t:GetAlpha(), 0, what .. ": the parchment is gone") end
        covered(SK, n, what)
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail boxes: a season notice stays solid when windows are see-through", function()
    local pve, pvpNotice
    local SK = skins(function() pve, pvpNotice = groupFinder() end)
    DaylightUI:Set("general", "windowAlpha", 0.3); stub.RunTimers()
    open(SK, pve); pvpNotice:Show(); pass(SK)
    T.eq(covered(SK, pvpNotice, "the notice").opts.bgAlpha, 1)
end)

T.test("retail boxes: a dialog and a window inside another window keep a background and their pictures", function()
    local f, dialog, icon, side
    local SK = skins(function()
        f = frame("Frame", "HelpFrame", UIParent, 600, 400); f:Hide()
        dialog = frame("Frame", nil, f)
        dialog.BG = frame("Frame", nil, dialog)
        dialog.BG.NineSlice = frame("Frame", nil, dialog.BG)
        tex(dialog.BG, "Bg", "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", true)
        icon = tex(dialog, "Picture", "delves-companion-background")
        side = frame("Frame", nil, f)
        side.NineSlice = frame("Frame", nil, side)
        tex(side, "Bg", "Interface\\FrameGeneral\\UI-Background-Rock", true)
    end)
    open(SK, f)
    covered(SK, dialog, "the dialog"); covered(SK, side, "the window inside")
    T.eq(icon:GetAlpha(), 1, "the dialog's picture stays")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The border over a map or an item's picture is a whole window frame of its own:
-- a background on it would hide what it goes around.
T.test("retail boxes: a border laid over a window's contents gets no background, nor does a plain page", function()
    local f, page
    local SK = skins(function()
        f = frame("Frame", "HelpFrame", UIParent, 600, 400); f:Hide()
        f.BorderFrame = frame("Frame", nil, f, 600, 400)
        f.BorderFrame.NineSlice = frame("Frame", nil, f.BorderFrame)
        tex(f.BorderFrame, "Bg", "Interface\\FrameGeneral\\UI-Background-Rock", true)
        page = frame("Frame", nil, f)
        tex(page, "Background", "housing-wood-frame")
    end)
    open(SK, f)
    T.isnil(SK.Kit.ShellOf(f.BorderFrame)); T.isnil(SK.Kit.ShellOf(page))
end)
