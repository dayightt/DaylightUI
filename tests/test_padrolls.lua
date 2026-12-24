local stub = require("stub")
local Fake = require("fake_padbars")
local ABW = require("abworld")
local PR = require("fake_padrolls")

-- The game's controller loot roll list in the Daylight UI look while the
-- controller HUD is on (Skins' Rolls/PadList.lua).

local function world(hud)
    local DUI = stub.Load({ actionbars = true, skins = true, before = function()
        ABW.newWorld({})
        DaylightUIDB.general = { padFeatures = true }
        Fake.Install()
        Fake.GamePad()
        PR.Controller()
        _G.InputIconTextureState = { Normal = "normal" }
        _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key) return { normal = "glyph-" .. key } end }
        PR.Install()
    end })
    stub.RunTimers()
    DUI:Set("ActionBars", "padHud.enabled", hud ~= false)
    stub.RunTimers()
    return DUI
end

local function done()
    _G.GamepadMode, _G.InputUtil, _G.GamepadActionBarStyleUtil, _G.GamepadMainActionBarFrame = nil, nil, nil, nil
    _G.InputIconTextureState, _G.InputIconTextureSetUtility, _G.C_GamePad = nil, nil, nil
end

-- Two rolls: an epic and a rare.
local function roll()
    PR.Item(11, { name = "Thunderfury", quality = 4, icon = 135349 })
    PR.Item(12, { name = "Lionheart Helm", quality = 3, icon = 133073 })
    PR.Start(11)
    PR.Start(12)
    stub.RunTimers()
end

local function erased(tex)
    local Kit = stub.skins.Kit
    for i = 1, tex:GetNumMaskTextures() do
        if tex:GetMaskTexture(i):GetTexture() == Kit.ERASE then return true end
    end
    return false
end

local function quality(q)
    local c = PR.QUALITY[q]
    return { c.r, c.g, c.b }
end

local function dressed(DUI, card, q, what)
    T.truthy(erased(card.Background), what .. ": no toast background")
    T.truthy(erased(card.Border), what .. ": no toast border")
    T.truthy(erased(card.IconFrame.Border), what .. ": no quality ring art")
    local s = DUI.Style.GetShell(card.IconFrame)
    T.truthy(s and s:IsShown(), what .. ": the icon in a shell")
    T.truthy(s.opts.lean, what .. ": a lean one")
    T.rgb(s.opts.borderColor, quality(q), what .. ": edged in the item's quality")
    local _, size, flags = card.Name:GetFont()
    T.truthy(type(flags) == "string" and flags:find("OUTLINE"), what .. ": the name outlined")
    T.near(size, DUI.Style.SIZE.small * DUI.DB.General().fontScale, 1e-6, what .. ": small")
    T.rgb({ card.Name:GetVertexColor() }, quality(q), what .. ": the name keeps the game's quality color")
    local t = card.Timer
    local p1, rel1, rp1, x1, y1 = t:GetPoint(1)
    local p2, rel2, rp2, x2, y2 = t:GetPoint(2)
    T.truthy(rel1 == card, what .. ": the timer hangs on its card")
    T.deq({ p1, rp1, x1, y1 }, { "BOTTOMLEFT", "BOTTOMLEFT", 0, 0 }, what .. ": the timer from the bottom left")
    T.truthy(rel2 == card, what .. ": on both ends")
    T.deq({ p2, rp2, x2, y2 }, { "BOTTOMRIGHT", "BOTTOMRIGHT", 0, 0 }, what .. ": to the bottom right")
    T.eq(t:GetHeight(), DUI.Pixel.Px(card, 2), what .. ": a 2 px line")
    T.truthy(t:GetStatusBarTexture():GetTexture() ~= "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar",
        what .. ": not the game's skill bar")
end

-- Runs Motion's tweens to their end (the panel's fade out).
local function settle()
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 20 do
        if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 0.1) end
    end
end

T.test("padrolls: a controller roll card has no box (the list has the windows' panel): icon in a shell with the quality border, outlined name, the timer on its bottom edge", function()
    local DUI = world(true)
    T.truthy(DUI.Pad.HudOn(), "the controller HUD is on")
    roll()
    local list = PR.list
    T.truthy(list:IsShown(), "the game shows its list")
    T.eq(list.NineSlice:GetAlpha(), 0, "not the game's panel border")
    T.eq(list.Bg:GetAlpha(), 0, "nor its background")
    local back = stub.skins.PadRolls.Back(list)
    T.truthy(back and back:IsShown(), "the windows' panel instead")
    T.truthy(DUI.Style.GetShell(back), "a window shell")
    T.truthy(back:GetFrameLevel() < list:GetFrameLevel(), "under the list")
    local fade = back.__duiMotion and back.__duiMotion.fade
    T.truthy(fade and fade:IsPlaying(), "fading in with the list")
    list:Hide()
    T.truthy(back:IsShown(), "fading out after it")
    settle()
    T.falsy(back:IsShown(), "goes with the list")
    T.eq(back:GetAlpha(), 1, "ready for next time")
    list:Show()
    T.truthy(back:IsShown(), "and comes back with it")
    -- Its switch, shared with the wheels' disc: off leaves the list without a panel.
    DUI:Set("ActionBars", "padHud.panels", false)
    stub.RunTimers()
    settle()
    T.falsy(back:IsShown(), "off: no panel")
    T.eq(list.NineSlice:GetAlpha(), 0, "and still not the game's")
    DUI:Set("ActionBars", "padHud.panels", true)
    stub.RunTimers()
    T.truthy(back:IsShown(), "on again")
    local _, _, flags = list.TitleContainer.TitleText:GetFont()
    T.truthy(type(flags) == "string" and flags:find("OUTLINE"), "the title outlined")
    T.eq(list.TitleContainer.TitleText:GetText(), "Loot Rolls", "the game's title")
    dressed(DUI, PR.CardOf(11), 4, "the epic")
    dressed(DUI, PR.CardOf(12), 3, "the rare")
    T.eq(#PR.Cards(), 2)
    done()
end)

T.test("padrolls: a card set up again by the list keeps the look", function()
    local DUI = world(true)
    roll()
    local rare = PR.CardOf(12)
    local shell = DUI.Style.GetShell(rare.IconFrame)
    -- A roll ends; the list hands its cards out again, the rare's card to the epic.
    -- Checked before the frame after: the card never shows the last roll's color.
    PR.Cancel(12)
    T.eq(PR.CardOf(11), rare, "the reused card")
    T.rgb(shell.opts.borderColor, quality(4), "the new roll's quality at once")
    stub.RunTimers()
    dressed(DUI, rare, 4, "the reused card")
    T.eq(DUI.Style.GetShell(rare.IconFrame), shell, "the same shell")
    T.eq(rare.Background:GetNumMaskTextures(), 1, "one mask, not one per refresh")
    -- A new roll: the list refreshes every card again.
    PR.Item(13, { name = "Bracers", quality = 2 })
    PR.Start(13)
    stub.RunTimers()
    dressed(DUI, PR.CardOf(11), 4, "after another refresh")
    dressed(DUI, PR.CardOf(13), 2, "the new card")
    T.eq(PR.made, 2, "the game made only the cards it needed")
    T.eq(rare.Background:GetNumMaskTextures(), 1, "still one mask")
    done()
end)

T.test("padrolls: Need, Greed and Pass still click the game's buttons", function()
    world(true)
    PR.Item(21, { name = "Thunderfury", quality = 4 })
    PR.Item(22, { name = "Tabard", quality = 2, canTransmog = true })
    PR.Start(21)
    PR.Start(22)
    stub.RunTimers()
    local box = PR.CardOf(21).LootButtonContainer
    for _, key in ipairs({ "NeedButton", "GreedButton", "PassButton", "TransmogButton" }) do
        T.eq(box[key]:GetScript("OnClick"), PR.scripts[box[key]], key .. ": the game's own click")
    end
    box.NeedButton:Click()
    box.GreedButton:Click()
    box.PassButton:Click()
    PR.CardOf(22).LootButtonContainer.TransmogButton:Click()
    T.deq(PR.rolled, { { 21, 1 }, { 21, 2 }, { 21, 0 }, { 22, 4 } }, "each roll reaches the game")
    T.truthy(PR.CardOf(22).LootButtonContainer.TransmogButton:IsShown(), "the game's Transmog choice shows")
    T.falsy(PR.CardOf(22).LootButtonContainer.GreedButton:IsShown(), "in place of Greed")
    -- Dressed like the mouse roll popups' buttons.
    local Kit = stub.skins.Kit
    T.truthy(Kit.ShellOf and Kit.ShellOf(box.NeedButton), "Need in the button look")
    T.eq(box.NeedButton:GetHighlightTexture():GetAlpha(), 0, "the game's glow gives way to the button look")
    T.eq(box.NeedButton:GetNormalTexture():GetAlpha(), 1, "the dice stay")
    local inside = stub.AddonScriptsInside(PR.list)
    T.eq(#inside, 0, "no OnShow, OnHide, OnEnable or OnDisable of Daylight UI's inside the list:\n" .. table.concat(inside, "\n"))
    done()
end)

T.test("padrolls: the need roll animation and its number still show", function()
    world(true)
    roll()
    local card = PR.CardOf(11)
    PR.NeedRoll(11, 87, true)
    T.truthy(card.NeedRollAnim:IsShown(), "the dice")
    T.truthy(card.NeedRollAnim.Animation:IsPlaying(), "rolling")
    T.eq(card.NeedRollAnim.RollNumber:GetText(), "|cff19ff1987|r", "the game's number in its color")
    T.eq(PR.sounds[#PR.sounds], SOUNDKIT.UI_NEED_ROLL_POSITIVE, "the game's sound")
    T.falsy(card.LootButtonContainer.NeedButton:IsShown(), "the buttons step aside, as the game does")
    T.eq(card.Timer:GetValue(), 0, "the timer empties")
    T.eq(card.NeedRollAnim:GetAlpha(), 1)
    done()
end)

T.test("padrolls: the Loot Rolls handle still moves it", function()
    local DUI = world(true)
    DUI.DB.Positions()["game.GroupLootContainer"] = { 120, -80 }
    roll()
    local list = PR.list
    local _, sy, _, h = DUI.GameMovers.RollSlot()
    local p, rel, rp, x, y = list:GetPoint(1)
    T.deq({ p, rel, rp, x, y }, { "BOTTOM", UIParent, "CENTER", 120, sy - h / 2 }, "on the Loot Rolls slot")
    T.eq(list:GetFrameStrata(), "DIALOG")
    DUI.DB.Positions()["game.GroupLootContainer"] = { -40, 10 }
    DUI.Fire("RollSlotMoved")
    T.eq(select(4, list:GetPoint(1)), -40, "follows the handle")
    T.deq({ list.__scripts.OnDragStart, list.__scripts.OnDragStop }, PR.scripts[list], "the game's drag")
    done()
end)

-- A roll button's sides in its box, from the one point the game gives it. The
-- box runs from 3 past the name (60 + 125) to the card's right edge.
local function sides(b)
    local W, H = 277 - 188, 67
    local p, _, _, x, y = b:GetPoint(1)
    local w, h = b:GetSize()
    local left = p == "LEFT" and x or p == "RIGHT" and W + x - w or (W - w) / 2 + x
    local bottom = p == "BOTTOM" and y or (H - h) / 2 + y
    return left, left + w, bottom, bottom + h
end

T.test("padrolls: the quality edge shows round the icon, and the roll buttons keep clear of each other", function()
    local DUI = world(true)
    roll()
    local card = PR.CardOf(11)
    local px = DUI.Pixel.Px(card.IconFrame, 1)
    local p1, rel1, _, x1, y1 = card.IconFrame.Icon:GetPoint(1)
    local p2, rel2, _, x2, y2 = card.IconFrame.Icon:GetPoint(2)
    T.deq({ p1, p2 }, { "TOPLEFT", "BOTTOMRIGHT" }, "the icon follows its frame")
    T.truthy(rel1 == card.IconFrame and rel2 == card.IconFrame)
    T.near(x1, px, 1e-6, "the edge's width inside, left"); T.near(y1, -px, 1e-6, "top")
    T.near(x2, -px, 1e-6, "right"); T.near(y2, px, 1e-6, "bottom")
    local box = card.LootButtonContainer
    for _, key in ipairs({ "GreedButton", "TransmogButton", "PassButton" }) do
        local l, r, b, t = sides(box[key])
        local nl, nr, nb, nt = sides(box.NeedButton)
        T.truthy(r <= nl or l >= nr or b >= nt or t <= nb, "Need clear of " .. key)
    end
    DUI:Set("ActionBars", "padHud.enabled", false)
    stub.RunTimers()
    T.eq(card.IconFrame.Icon:GetNumPoints(), 1, "HUD off: the game's icon spot")
    T.eq(card.IconFrame.Icon:GetWidth(), 34, "and size")
    T.eq(box.NeedButton:GetWidth(), 32, "the game's button size")
    DUI:Set("ActionBars", "padHud.enabled", true)
    stub.RunTimers()
    T.eq(card.IconFrame.Icon:GetNumPoints(), 2, "on again: inside the edge again")
    T.truthy(box.NeedButton:GetWidth() < 32, "and the smaller buttons")
    done()
end)

T.test("padrolls: with the controller HUD off the list is untouched", function()
    local DUI = world(false)
    T.falsy(DUI.Pad.HudOn())
    roll()
    local card = PR.CardOf(11)
    T.eq(PR.list.NineSlice:GetAlpha(), 1, "the game's panel")
    T.eq(card.Background:GetNumMaskTextures(), 0, "the game's toast")
    T.eq(card.Border:GetNumMaskTextures(), 0)
    T.isnil(DUI.Style.GetShell(card.IconFrame), "no shell")
    T.isnil(stub.skins.Kit.ShellOf(card.LootButtonContainer.NeedButton), "the game's buttons")
    T.eq(select(2, card.Name:GetFont()), select(2, GameFontNormal:GetFont()), "the game's font")
    local p, _, _, x, y = card.Timer:GetPoint(1)
    T.deq({ p, x, y }, { "BOTTOMLEFT", 3, 2 }, "the game's timer")
    T.eq(card.Timer:GetStatusBarTexture():GetTexture(), "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar")
    -- Switched on and off again in the same session: the game's look comes back.
    DUI:Set("ActionBars", "padHud.enabled", true)
    stub.RunTimers()
    T.truthy(erased(card.Background), "dressed while on")
    DUI:Set("ActionBars", "padHud.enabled", false)
    stub.RunTimers()
    settle()
    T.eq(PR.list.NineSlice:GetAlpha(), 1, "the game's panel is back")
    T.falsy(stub.skins.PadRolls.Back(PR.list):IsShown(), "and Daylight UI's is gone")
    T.falsy(erased(card.Background), "the game's toast is back")
    T.falsy(DUI.Style.GetShell(card.IconFrame):IsShown(), "the shell is gone")
    T.eq(select(2, card.Name:GetFont()), select(2, GameFontNormal:GetFont()), "the game's font is back")
    T.deq({ (card.Timer:GetPoint(1)), select(4, card.Timer:GetPoint(1)) }, { "BOTTOMLEFT", 3, 2 }, "the game's timer is back")
    T.eq(card.Timer:GetHeight(), 8)
    T.eq(card.Timer:GetStatusBarTexture():GetTexture(), "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar")
    done()
end)

T.test("padrolls: no field was written on the game's cards", function()
    local function fields(hud)
        world(hud)
        roll()
        PR.NeedRoll(11, 50, false)
        local out = PR.Fields(PR.CardOf(12), "card")
        for k in pairs(PR.Fields(PR.list, "list", 1)) do out[k] = true end
        done()
        return out
    end
    local game, ours = fields(false), fields(true)
    local extra = {}
    for k in pairs(ours) do
        if not game[k] then extra[#extra + 1] = k end
    end
    table.sort(extra)
    T.truthy(next(game) ~= nil, "the walk saw the game's fields")
    T.eq(#extra, 0, "fields written by Daylight UI:\n" .. table.concat(extra, "\n"))
end)
