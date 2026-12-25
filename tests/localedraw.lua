-- Drawing whole pages in a language, shared by test_locale and the two
-- test_locale_draw files. Each language loads the whole UI, so the languages are
-- split over two files: one file would run into the time limit in tests/run.lua.
local stub = require("stub")
local K = require("locale_keys")

local D = {}

-- Opens a page and, on a page with tabs, each tab in turn (a tab's cards are
-- only made the first time it shows), calling fn(where) at each.
function D.EveryTab(DUI, id, fn)
    local P = DUI.OptionsPanel
    P.Show(id)
    local pf = P.PageFrame()
    if not (pf and pf.tabs) then return fn and fn("page " .. id) end
    for _, tab in ipairs(pf.tabs) do
        P.SetTab(tab)
        if fn then fn("page " .. id .. " (" .. tab .. ")") end
    end
end

-- Each language's real lines drawn on every options page, the setup guide
-- and test mode without errors. A translation is only ever text, but this
-- is where one used as more than text would show up.
function D.Languages(half)
    local files, order = K.LanguageFiles(), {}
    for locale in pairs(files) do order[#order + 1] = locale end
    table.sort(order)
    for i = half, #order, 2 do
        local locale = order[i]
        local lines = K.LoadLanguage(files[locale], locale)
        local DUI = stub.Load{ module = true, actionbars = true, buffs = true, bags = true, nameplates = true,
            tooltip = true, procs = true, qol = true, auctionhouse = true, chat = true, infopanel = true, skins = true, quests = true,
            locale = function(L) for k, v in pairs(lines) do L[k] = v end end }
        T.eq(DUI.L["Width"], lines["Width"] or "Width", locale .. " is in")
        for id in DUI.Options.Pages() do D.EveryTab(DUI, id) end
        DUI.OptionsPanel.Search("sha")
        local I = DUI.Installer
        I.Show()
        I.Start("tour")
        for _, s in ipairs(I.Steps()) do I.Go(s.id) end
        DUI.SetTestMode(true)
        stub.RunTimers()
        DUI.SetTestMode(false)
    end
end

return D
