-- Registers the tooltips with the DaylightUI core.

local _, ns = ...

-- With PrettyTooltip drawing tooltips this module stands down, except for the
-- health bar its panels borrow (Tip.BarOnly).
local function off() return DaylightUI.PrettyAside.Draws() end

DaylightUI:RegisterModule("Tooltip", {
    -- The module's parts, so a file missing after an update disables the
    -- module with one line in chat instead of erroring.
    ns = ns,
    parts = { "Tooltip", "TipSpecs", "RichRead", "RichPanel", "RichLayout", "RichPlayers", "RichItems", "RichSpells", "RichWorld", "RichForeign", "RichPill", "Rich", "RichSample", "TipGhost", "RichDesign" },
    label = "Tooltips",
    order = 140,
    defaults = ns.DEFAULTS,
    options = ns.OPTIONS,
    OnEnable = function(mod)
        -- Before anything reads the sizes; a profile switch reloads, so this sees each one.
        DaylightUI.SafeCall(ns.UpgradeSizes, DaylightUI.DB.Active())
        DaylightUI.SafeCall(ns.UpgradeLayout, DaylightUI.DB.Active())
        DaylightUI.SafeCall(ns.UpgradeSpec, DaylightUI.DB.Active())
        if off() then ns.Tooltip.BarOnly(mod) else ns.Tooltip.Build(mod); ns.TipSpecs.Watch() end
    end,
    OnSettingChanged = function(mod) if not off() then ns.Tooltip.Refresh(mod); ns.TipSpecs.Watch() end end,
    OnStyleChanged = function(mod) if not off() then ns.Tooltip.Refresh(mod) end end,
})
