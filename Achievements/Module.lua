-- Registers the achievements window with the core. It is retail's: Forever has the Legacy
-- window instead. Switched by the "enabled" setting, from the options or either window.

local _, DUI = ...
DUI.Achievements = DUI.Achievements or {}
local ns = DUI.Achievements

DUI:RegisterModule("Achievements", {
    label = "Achievements",
    order = 133,
    section = "QoL", pageOrder = 137, windowCard = true,
    ns = ns,
    parts = { "Data", "Scan", "Rows", "Detail", "Categories", "Overview", "View", "Stats", "Window" },
    defaults = ns.DEFAULTS,
    options = ns.OPTIONS,
    OnEnable = function(mod)
        ns.module = mod
        if not DUI.IS_RETAIL then return end
        ns.Window.InitSwap()
        if mod.db.enabled == true then ns.Window.Build(mod) end
    end,
    OnSettingChanged = function()
        if not DUI.IS_RETAIL then return end
        ns.Window.swap.Apply()
        ns.Window.Apply()
    end,
    OnStyleChanged = function() ns.Window.Apply() end,
})
