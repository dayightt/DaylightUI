-- Registers the unit frames with the DaylightUI core.

local _, ns = ...

DaylightUI:RegisterModule("UnitFrames", {
    -- Every file that defines a part. If one is missing after an update, the
    -- module turns itself off with a single line in chat.
    ns = ns,
    parts = { "UF", "UnitSpec", "HealSpells", "AuraLists", "Auras", "Spots", "AuraGroups", "Indicators", "Texts", "Looks", "Combo", "Happiness", "HealLook", "FormModel", "DruidBars", "Blizzard", "Group", "Raid", "RaidPets", "PartyPets", "PartyTargets", "PartyCasts", "Party", "Stacks", "Arena", "ArenaParts", "Boss", "Vehicle", "TileInfo", "HealerMana", "Leader", "Pull", "Test", "Sample",
               "PageSample", "Sweep", "Layers", "CastBar", "PowerBar", "Personal", "Skyriding", "Resources", "Arrive", "Moments", "Socket", "Ignite", "Swing", "GroupParts", "GroupPrivate",
               "ClickCast", "ClickBinder", "ClickCastPage", "AuraListsPage", "SpecBoard" },
    label = "Unit Frames",
    defaults = ns.DEFAULTS,
    options = ns.OPTIONS,
    OnEnable = function(mod) ns.Build(mod) end,
    -- A list edit only changes what the aura rows match, no layout.
    OnSettingChanged = function(mod, path)
        ns.PieceSpotPicked(path)
        if ns.AuraLists.IsListPath(path) then ns.AuraLists.Changed() else ns.Refresh(mod, path) end
    end,
    -- Several settings changed together (DUI.Batch): the frames redraw once,
    -- as far as the widest of them reaches.
    OnSettingsChanged = function(mod, paths)
        local lists, last = false, nil
        for _, path in ipairs(paths) do ns.PieceSpotPicked(path) end
        for _, path in ipairs(paths) do
            if ns.AuraLists.IsListPath(path) then
                lists = true
            else
                if last then ns.Refresh(mod, last, true) end
                last = path
            end
        end
        if lists then ns.AuraLists.Changed() end
        if last then ns.Refresh(mod, last) end
    end,
    OnStyleChanged = function(mod)
        ns.Refresh(mod)
        -- Icons whose border wears the accent or class color: the client owns them,
        -- so the style repaint skips them.
        ns.Auras.RepaintBorders()
    end,
    -- Sample frames shown inside other windows, like the setup guide (Sample.lua).
    Samples = function(_, parent) return ns.Sample.Pair(parent) end,
})
