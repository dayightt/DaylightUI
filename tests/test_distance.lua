local stub = require("stub")

-- General `distance`: yards (the game's unit) or meters, for every distance
-- Daylight UI writes and the game's text it repaints.

local function meters(DUI, on)
    DUI:Set("general", "distance", on and "meters" or "yards")
    stub.RunTimers()
end

T.test("distance: yards out of the box, and a profile saved before the switch stays in yards", function()
    local DUI = stub.Load{ before = function() DaylightUIDB = { general = { numbers = "exact" } } end }
    T.eq(DUI:Get("general", "numbers"), "exact", "the saved settings were read")
    T.eq(DUI:Get("general", "distance"), "yards")
    T.falsy(DUI.Distance.Meters())
    T.eq(DUI.Distance.Convert("30 yd range"), "30 yd range", "the game's text untouched")
    T.eq(DUI.Distance.Short(30, true), "30 yd")
    T.eq(DUI.Distance.Short("8-35"), "8-35 yd")
end)

T.test("distance: meters rewrites the game's yards, singular, plural, ranges and any case", function()
    local DUI = stub.Load{}
    meters(DUI, true)
    local C = DUI.Distance.Convert
    T.eq(C("30 yd range"), "27 m range")
    T.eq(C("8-35 yd range"), "7.3-32 m range", "a minimum and maximum range")
    T.eq(C("Enemies within 8 yards take 40 damage."), "Enemies within 7.3 meters take 40 damage.")
    T.eq(C("Charges an enemy up to 25 yards away."), "Charges an enemy up to 23 meters away.")
    T.eq(C("Moves you 1 yard forward."), "Moves you 0.9 meters forward.")
    T.eq(C("Reach 100 Yards"), "Reach 91 meters")
    T.eq(C("Within 1,000 yards."), "Within 914 meters.")
    T.eq(C("30 yds"), "27 m")
    T.eq(C("Lasts 30 sec."), "Lasts 30 sec.", "no distance, no change")
    T.eq(C("Capture 2 graveyards"), "Capture 2 graveyards", "a graveyard is no yard")
    T.eq(C("|cff00ff0030 yards|r"), "|cff00ff0030 yards|r", "digits inside a color code are not a number")
    local secret = stub.Secret("30 yd range")
    T.eq(C(secret), secret, "a secret line comes back as it was")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("distance: numbers written in meters, live ones whole", function()
    local DUI = stub.Load{}
    _G.IN_GAME_NAVIGATION_RANGE = "%s yds"
    T.eq(DUI.Distance.Live(120.4), "120 yds", "the game's own way")
    meters(DUI, true)
    T.eq(DUI.Distance.Short(30, true), "27 m")
    T.eq(DUI.Distance.Short(5), "4.6 m", "under 10, one decimal")
    T.eq(DUI.Distance.Short(5, true), "5 m", "a live one stays whole")
    T.eq(DUI.Distance.Short("8-35"), "7.3-32 m")
    T.eq(DUI.Distance.Live(120.4), "110 m")
    _G.IN_GAME_NAVIGATION_RANGE = nil
end)

T.test("distance: a non-English client's text stays as the game wrote it", function()
    local before = _G.GetLocale
    _G.GetLocale = function() return "deDE" end
    local ok, err = pcall(function()
        local DUI = stub.Load{}
        meters(DUI, true)
        T.eq(DUI.Distance.Convert("Reichweite 30 m"), "Reichweite 30 m")
    end)
    _G.GetLocale = before
    if not ok then error(err, 0) end
end)

T.test("distance: sentences colored in yards come back in meters after the switch, and back again", function()
    local DUI = stub.Load{}
    local Tips, H = DUI.Tips, DUI.Win.Parts.Hex
    local pop = H({ DUI.Style.Pop() })
    T.eq(Tips.Numbers("within 8 yards"), "within " .. pop .. "8|r yards")
    meters(DUI, true)
    T.eq(Tips.Numbers("within 8 yards"), "within " .. pop .. "7.3|r meters")
    meters(DUI, false)
    T.eq(Tips.Numbers("within 8 yards"), "within " .. pop .. "8|r yards", "no copy kept from the other unit")
end)

T.test("distance: a yards slider shows meters and takes meters typed in", function()
    local DUI = stub.Load{}
    local W = DUI.Widgets
    local item = { key = "range", min = 20, max = 60, step = 1, unit = "yd" }
    T.eq(W.FormatValue(item, 60), "60", "yards: the bare number, as before")
    T.eq(W.SnapValue(item, W.ParseValue(item, "45")), 45)
    meters(DUI, true)
    T.eq(W.FormatValue(item, 60), "55 m")
    T.eq(W.SnapValue(item, W.ParseValue(item, "55 m")), 60, "55 m typed is 60 yards")
end)

T.test("distance: the switch is on General > Appearance and the nameplate slider uses it", function()
    local DUI = stub.Load{ nameplates = true }
    local found, plates
    for id, page in DUI.Options.Pages() do
        for _, card in ipairs(page.groups or {}) do
            for _, item in ipairs(card.items or {}) do
                if id == "appearance" and item.key == "distance" then found = item end
                if item.key == "range" and item.label == "View distance" then plates = item end
            end
        end
    end
    T.truthy(found, "a Distances row on Appearance")
    T.eq(found.type, "dropdown")
    T.truthy(plates, "the nameplates' view distance")
    T.eq(plates.unit, "yd")
end)
