-- Retail's transmog window in Daylight UI's look (DaylightUI_Skins/Packs/Retail.lua):
-- what is picked, worn and under the mouse still shows. Over tests/transmogworld.lua.
local stub = require("stub")
local TW = require("transmogworld")

local function walk(SK)
    for _ = 1, 10 do stub.RunOnUpdate(SK.Kit.walker, 0.02) end
    stub.RunTimers()
end
local function tick(SK) stub.RunOnUpdate(SK.Kit.quietPoller, 0.02) end

local function login()
    stub.Load({ game = "retail", skins = true, before = TW.Install })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    local SK = stub.skins
    TW.frame:Show(); stub.RunTimers(); walk(SK); tick(SK); stub.RunTimers()
    return SK
end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function edge(SK, b) return SK.Kit.ShellOf(b).opts.borderColor end
local function lit(SK, b) return SK.Kit.RowOf(b) ~= nil and SK.Kit.RowOf(b).picked == true end

T.test("transmog: the outfit you look at is lit, and the light follows a click", function()
    local SK = login()
    local a, b = TW.rows[1].OutfitButton, TW.rows[2].OutfitButton
    T.truthy(lit(SK, a), "the first outfit"); T.falsy(lit(SK, b))
    T.truthy(SK.Kit.RowOf(a).fill:IsShown(), "its fill")
    T.truthy(edge(SK, a) ~= edge(SK, b), "an outline of its own")
    TW.View(2); tick(SK)
    T.falsy(lit(SK, a)); T.truthy(lit(SK, b), "the second one now")
    T.falsy(SK.Kit.RowOf(a).fill:IsShown())
    -- The game puts the yellow back on the name it leaves.
    local r, g = a.TextContent.Name:GetTextColor()
    local LABEL = DaylightUI.Style.INK.LABEL
    T.near(r, LABEL[1], 0.01, "the old name tan again"); T.near(g, LABEL[2], 0.01)
    T.near(select(3, b.TextContent.Name:GetTextColor()), 1, 0.01, "the new one white")
    clean()
end)

T.test("transmog: the outfit you wear has a lit icon, Show Equipped Gear too", function()
    local SK = login()
    local gear = TW.frame.OutfitCollection.ShowEquippedGearSpellFrame.Button
    T.truthy(lit(SK, TW.rows[2].OutfitIcon), "worn"); T.falsy(lit(SK, TW.rows[1].OutfitIcon)); T.falsy(lit(SK, gear))
    TW.Wear(3); tick(SK)
    T.truthy(lit(SK, TW.rows[3].OutfitIcon)); T.falsy(lit(SK, TW.rows[2].OutfitIcon))
    TW.Wear(nil); tick(SK)
    T.truthy(lit(SK, gear), "your own gear shows"); T.falsy(lit(SK, TW.rows[3].OutfitIcon))
    T.eq(TW.rows[1].OutfitIcon.Icon:GetAlpha(), 1, "the icons stay"); T.eq(gear.Icon:GetAlpha(), 1)
    -- The buttons are bigger than their icons.
    for _, b in ipairs({ TW.rows[2].OutfitIcon, gear }) do
        for _, key in ipairs({ "fill", "wash" }) do
            local tex = SK.Kit.RowOf(b)[key]
            for i = 1, tex:GetNumPoints() do
                T.eq(select(2, tex:GetPoint(i)), b.Icon, key .. " stays inside the icon's outline")
            end
        end
    end
    T.eq(gear.BlackCover:GetAlpha(), 1, "the game's cover for a spell you can't use stays")
    clean()
end)

T.test("transmog: outfits and icons answer the mouse", function()
    local SK = login()
    local gear = TW.frame.OutfitCollection.ShowEquippedGearSpellFrame.Button
    for _, b in ipairs({ TW.rows[3].OutfitButton, TW.rows[3].OutfitIcon, gear }) do
        local rest = edge(SK, b)
        b:GetScript("OnEnter")(b)
        T.truthy(edge(SK, b) ~= rest, "lighter under the mouse")
        T.truthy(SK.Kit.RowOf(b).wash, "and washed")
        b:GetScript("OnLeave")(b)
        T.eq(edge(SK, b), rest)
    end
    clean()
end)

T.test("transmog: the game's save and new flashes play, its own selected cards never come back", function()
    local SK = login()
    local b = TW.rows[1].OutfitButton
    -- AnimSaved ends with these at full (setToFinalAlpha).
    T.truthy(SK.Kit.Erased(b.Selected)); T.truthy(SK.Kit.Erased(b.SelectedPurple))
    T.falsy(SK.Kit.Erased(b.Glow)); T.falsy(SK.Kit.Erased(b.GlowPurple))
    clean()
end)

T.test("transmog: the Trial of Style outfit stands out from the others", function()
    local SK = login()
    TW.event = true
    TW.data[3].isEventOutfit = true
    TW.Wear(2)
    TW.frame:Hide(); TW.frame:Show(); stub.RunTimers(); walk(SK)
    T.eq(edge(SK, TW.rows[3].OutfitButton), DaylightUI.Style.INK.MONEY)
    T.truthy(edge(SK, TW.rows[2].OutfitButton) ~= DaylightUI.Style.INK.MONEY)
    clean()
end)

T.test("transmog: Unassigned or Use Equipped, the one in use is lit", function()
    local SK = login()
    T.truthy(lit(SK, TW.unassigned)); T.falsy(lit(SK, TW.equipped))
    TW.Choose(TW.equipped); tick(SK)
    T.falsy(lit(SK, TW.unassigned)); T.truthy(lit(SK, TW.equipped))
    T.near(TW.unassigned.Text:GetTextColor(), DaylightUI.Style.INK.LABEL[1], 0.01, "its words tan again")
    clean()
end)

T.test("transmog: the help button sits after the title, not under it", function()
    login()
    local help, title = TW.frame.HelpPlateButton, TW.frame.TitleContainer.TitleText
    local point, to, rel, x = help:GetPoint(1)
    T.eq(point, "CENTER"); T.eq(to, TW.frame); T.eq(rel, "TOPLEFT")
    -- The picture in it is about 24 wide.
    T.truthy(x - 12 >= stub.skins.Kit.TITLE_X + title:GetStringWidth(), "clear of the words")
    clean()
end)
