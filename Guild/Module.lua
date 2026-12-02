-- Registers the guild window with the core. It lives in the core addon and is switched
-- by the "enabled" setting, from the options or either window (Window.swap).

local _, DUI = ...
DUI.Guild = DUI.Guild or {}
local ns = DUI.Guild

DUI:RegisterModule("Guild", {
    label = "Guild",
    order = 132,
    section = "QoL", pageOrder = 136, windowCard = true,   -- a card on Extras > Windows
    ns = ns,
    parts = { "Data", "Window", "Clubs", "Menus", "Card", "Roster", "Chat", "Info", "News" },
    defaults = ns.DEFAULTS,
    options = ns.OPTIONS,
    OnEnable = function(mod)
        ns.module = mod
        ns.Data.Start()
        ns.Window.SwapInit()
        if ns.Window.Ours() then ns.Window.Build(mod) end
    end,
    OnSettingChanged = function()
        if ns.Window.swap then ns.Window.swap.Apply() end
        ns.Window.Apply()
    end,
    OnStyleChanged = function()
        if ns.Window then ns.Window.Apply() end
    end,
})
