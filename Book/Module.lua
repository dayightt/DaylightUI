-- Registers the spellbook and talents window with the core. It ships inside
-- the core addon and is switched by the "enabled" setting, from the options or
-- either window's swap button.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book

DUI:RegisterModule("Book", {
    label = "Spellbook",
    order = 126,
    section = "QoL", pageOrder = 130, windowCard = true,   -- shows as a card on Extras > Windows
    ns = ns,
    parts = { "TalentData", "RetailTrees", "Arrows", "Spend", "Talents", "RetailPage", "Hero", "Specs", "PvpTalents", "LoadoutString", "Builds", "Loadouts", "SpellData", "RetailSpells", "Cast", "Spells", "Groups", "Training", "Fight", "Window" },
    defaults = ns.DEFAULTS,
    options = ns.OPTIONS,
    OnEnable = function(mod)
        ns.module = mod
        DUI.bookOwnWindow = mod.db.enabled == true
        if ns.Window then ns.Window.SwapInit() end
        if ns.Window and mod.db.enabled == true then ns.Window.Build(mod) end
    end,
    OnSettingChanged = function()
        if ns.Window then ns.Window.SwapApply() end
        if ns.Window then ns.Window.Apply() end
    end,
    OnStyleChanged = function()
        if ns.Window then ns.Window.Apply() end
    end,
})
