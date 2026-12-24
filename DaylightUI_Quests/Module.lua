-- Registers the quest tracker with the DaylightUI core.

local _, ns = ...
local isSecret = DaylightUI.IsSecret

DaylightUI:RegisterModule("Quests", {
    label = "Quest Tracker",
    order = 122,
    ns = ns,
    parts = { "Blizzard", "Data", "Layout", "Look", "Rows", "Animate", "Items", "Clicks", "Details", "Scenario", "Sections", "Journal", "Scroll", "Tracker", "Progress", "Nav", "Spots", "Route", "Arrow", "Bridge", "Gather", "Voice", "Choice", "GiverTips" },
    defaults = ns.DEFAULTS,
    options = ns.OPTIONS,
    OnEnable = function(mod)
        if ns.Tracker then ns.Tracker.mod = mod end   -- read even when this tracker isn't built
        if ns.Blizzard.starved and ns.Tracker then ns.Tracker.Build(mod) end
        if ns.Journal then ns.Journal.Enable(mod) end
        if ns.Progress then ns.Progress.Enable(mod) end
        if ns.Nav then ns.Nav.Enable(mod) end
        if ns.Route then ns.Route.Enable(mod) end
        if ns.Arrow then ns.Arrow.Enable(mod) end
        if ns.GiverTips then ns.GiverTips.Enable(mod) end
        if ns.Choice then ns.Choice.Enable() end
        -- The nameplates' quest mark asks what a unit is wanted for: kill, loot, use or
        -- explore (Questie's answer when it's on, otherwise looked up in QuestieDB),
        -- shown in the accent. Gone when the module is off.
        DaylightUI.QuestKindForUnit = function(guid)
            if type(guid) ~= "string" or isSecret(guid) then return nil end
            local kind = ns.Bridge and ns.Bridge.PlateKind(guid)
            -- Questie's answer wins, so QuestieDB is only asked without one.
            if not kind then
                local npc = ns.GiverTips and ns.GiverTips.NpcID(guid)
                if npc then kind = ns.Spots.NeedsNpc(npc) end
            end
            if not kind then return nil end
            local r, g, b = DaylightUI.Style.Accent()
            return kind, r, g, b
        end
        -- Questie's tracker and NPC tooltip lines step aside for these (DUI.QuestieAside
        -- in the core), which may have checked before this module was on.
        DaylightUI.Fire("QuestMapsChanged")
    end,
    OnSettingChanged = function(mod, path)
        if string.sub(path, 1, 8) == "progress" then
            if ns.Progress then ns.Progress.Refresh() end
            return
        end
        if string.sub(path, 1, 9) == "mapQuests" then
            -- Questie's own NPC tooltip lines step aside for these (DUI.QuestieAside).
            DaylightUI.Fire("QuestMapsChanged")
            return
        end
        if string.sub(path, 1, 4) == "nav." or path == "nav" then
            if ns.Nav then ns.Nav.Refresh() end
            if ns.Route then ns.Route.Refresh() end
            if ns.Arrow then ns.Arrow.Refresh() end
            return
        end
        if path == "tracker" then
            if ns.Tracker then ns.Tracker.Follow() end
            -- Questie's tracker follows this choice (DUI.QuestieAside).
            DaylightUI.Fire("QuestMapsChanged")
            -- Questie only builds its tracker while loading (its own toggle reloads too),
            -- so switching to it needs a reload. Switching back doesn't.
            if ns.Bridge and ns.Bridge.Loaded() then
                if DaylightUI:Get("Quests", "tracker") == false then
                    DaylightUI.EditMode.AskReload(DaylightUI.L["Questie's tracker shows after a reload. Reload now?"])
                end
            else
                -- The game sets its tracker up once, at login: either way needs a reload.
                DaylightUI.EditMode.AskReload(DaylightUI.L["The quest tracker changes after a reload. Reload now?"])
            end
            return
        end
        if path == "journal" or path == "journalHoverIcons" then
            if ns.Journal then ns.Journal.Apply() end
            return
        end
        if string.sub(path, 1, 7) == "journal" then
            if ns.Journal then ns.Journal.OnStyleChanged() end
            return
        end
        -- A list picked in the settings starts on all of it, not on a This zone left from before.
        if path == "filter" then mod.db.logZone = false end
        if ns.Tracker and ns.Tracker.built then ns.Tracker.Apply(path) end
        -- Questie hides untracked quests' map icons except with the whole-log filter.
        if path == "filter" or path == "logZone" then DaylightUI.Fire("QuestMapsChanged") end
        -- The journal uses the tracker's colors and tags.
        if ns.Journal then ns.Journal.OnStyleChanged() end
    end,
    OnStyleChanged = function()
        if ns.Tracker and ns.Tracker.built then ns.Tracker.Apply() end
        if ns.Journal then ns.Journal.OnStyleChanged() end
        if ns.Nav then ns.Nav.OnStyleChanged() end
        if ns.Arrow then ns.Arrow.OnStyleChanged() end
        -- The card's headings use the accent, so an open card repaints.
        local card = ns.Details and ns.Details.card
        if card and card:IsShown() and card.quest then ns.Details.Show(card.quest) end
    end,
})
