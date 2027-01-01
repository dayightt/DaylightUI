-- Trying the Classic theme: the question for players from before it, and the setup
-- guide's first page for new ones.
local stub = require("stub")

local function load(game, before)
    local DUI = stub.Load({ game = game == "retail" and "retail" or nil, login = false, themePage = true })
    if before then before(DUI) end
    stub.FireEvent("PLAYER_LOGIN")
    return DUI
end
local function setUp(DUI)
    DUI.Installer.Mark("installed")
    DUI.Installer.MarkSeen()
end
local function enter()
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    stub.RunTimers()
end
local function asked(DUI) local s = DUI.Widgets.Asking() return s and s.key == "classicTheme" end

for _, game in ipairs({ "forever", "retail" }) do
    local function t(name, fn) T.test("classic theme question (" .. game .. "): " .. name, fn) end

    t("an existing player is asked once; No changes nothing and never asks again", function()
        local DUI = load(game, setUp)
        enter()
        T.truthy(asked(DUI), "asked")
        DUI.Widgets.Answer(false)
        T.falsy(DUI:Get("general", "classicTheme"))
        enter()
        T.falsy(asked(DUI), "not again")
    end)

    t("closing it is a No", function()
        local DUI = load(game, setUp)
        enter()
        DUI.Widgets.CloseAsk()
        T.falsy(DUI:Get("general", "classicTheme"))
        T.truthy(DUI.DB.Root().classicAsked)
    end)

    t("Yes turns it on for after the reload", function()
        local DUI = load(game, setUp)
        enter()
        T.truthy(DUI.Widgets.Asking().reload, "its button reloads")
        DUI.Widgets.Asking().onYes()
        T.eq(DUI:Get("general", "classicTheme"), true)
        T.falsy(DUI.Gilt.On(), "not before the reload")
    end)

    t("in a fight it waits; a new character gets the guide instead; on already: nothing", function()
        local DUI = load(game, setUp)
        stub.EnterCombat()
        enter()
        T.falsy(asked(DUI), "not in a fight")
        stub.LeaveCombat()
        stub.RunTimers()
        T.truthy(asked(DUI), "after it")
        DUI = load(game)
        enter()
        T.falsy(asked(DUI), "a new character")
        DUI = load(game, function(D) setUp(D); D:Set("general", "classicTheme", true) end)
        enter()
        T.falsy(asked(DUI), "already on")
    end)

    t("the guide starts with Modern and Classic, before the layouts", function()
        local DUI = load(game)
        local I = DUI.Installer
        if not DUI.InstallerUI.IsShown() then I.Show() end
        T.eq(I.flow.page, "theme")
        local page = I.pages.theme
        T.eq(page.picked, "modern", "Modern unless they pick")
        T.eq(#page.cards, 2)
        page.cards[2]:GetScript("OnClick")(page.cards[2])
        T.eq(page.picked, "classic")
        T.falsy(DUI:Get("general", "classicTheme"), "nothing saved yet")
        page.go:GetScript("OnClick")(page.go)
        T.eq(I.flow.page, "welcome", "then the layouts")
        I.pages.welcome.back:GetScript("OnClick")(I.pages.welcome.back)
        T.eq(I.flow.page, "theme")
        T.eq(I.pages.theme.picked, "classic", "still picked")
    end)

    t("every way through the guide saves the pick", function()
        for _, way in ipairs({ "quick", "tour" }) do
            for _, classic in ipairs({ true, false }) do
                local DUI = load(game)
                local I = DUI.Installer
                if not DUI.InstallerUI.IsShown() then I.Show() end
                if classic then I.PickTheme(true) end
                DUI.EditMode.Install = function() return true end
                DUI.EditMode.UseProfile = function() return true end
                I.Start(way, "Healer")
                I.ToFinish()
                T.truthy(I.flow.finished, way .. " finished")
                T.truthy(I.flow.reload)
                local name = DUI.Profiles.Assigned and DUI.Profiles.Assigned(I.CurrentSlot())
                local found = 0
                for _, p in pairs(DUI.DB.Root().profileData) do
                    if p.general and p.general.classicTheme == true then found = found + 1 end
                end
                T.eq(found > 0, classic, way .. tostring(name))
                T.truthy(DUI.DB.Root().classicAsked, "no question later")
            end
        end
    end)

    t("keeping a setup without touching the look leaves it alone", function()
        local DUI = load(game, setUp)
        local I = DUI.Installer
        DUI:Set("general", "classicTheme", true)
        I.Show()
        T.eq(I.pages.theme.picked, "classic", "shows what's in use")
        DUI.EditMode.Install = function() return true end
        DUI.EditMode.UseProfile = function() return true end
        I.Start("keep", DUI.DB.ActiveName())
        I.ToFinish()
        T.eq(DUI:Get("general", "classicTheme"), true)
    end)
end
