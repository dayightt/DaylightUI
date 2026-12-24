-- The options window's groups: every page listed once, under what a player
-- looks for on screen rather than which module made it. Page ids, labels and
-- sections stay as registered; this only says where each page is listed and,
-- for a few, the clearer name it is listed under. Labels are English and get
-- translated when drawn, like page and section labels.

local _, DUI = ...
local Options = DUI.Options

local UNIT_FRAMES = {
    "UnitFrames.player", "UnitFrames.target", "UnitFrames.focus", "UnitFrames.party", "UnitFrames.raid",
    "UnitFrames.raid20", "UnitFrames.raid40", "UnitFrames.arena", "UnitFrames.targettarget",
    "UnitFrames.focustarget", "UnitFrames.partyTarget", "UnitFrames.pet", "UnitFrames.pettarget",
    "UnitFrames.colors", "UnitFrames.portraits", "UnitFrames.castbars", "UnitFrames.swing",
    "UnitFrames.druidbars", "UnitFrames.personal", "UnitFrames.extras", "UnitFrames.clickcast",
    "UnitFrames.auralists", "UnitFrames.leader",
}

-- Retail's class resources have their own page, after the personal display.
if DUI.IS_RETAIL then
    for i, id in ipairs(UNIT_FRAMES) do
        if id == "UnitFrames.personal" then table.insert(UNIT_FRAMES, i + 1, "UnitFrames.resources") break end
    end
end

-- Top to bottom. heading starts a run of groups under a small title. A page
-- that isn't registered in a given game (its module off, the controller mode
-- off, no plugins) is simply not there.
-- modules: whose on/off dots the group carries. Each module is in one group
-- only, so a page borrowed from another module (Loot feed is Quality of Life's)
-- never shows a dot that would switch off far more than that page.
Options.GROUPS = {
    { id = "home", label = "Home", pages = { "home" } },
    { id = "look", label = "Look", pages = { "appearance", "gradients", "fade", "layout" } },
    { id = "unitframes", label = "Unit frames", modules = { "UnitFrames" }, heading = "On screen", pages = UNIT_FRAMES },
    { id = "actionbars", label = "Action bars", modules = { "ActionBars" }, pages = { "ActionBars.barlayout", "ActionBars.bars", "ActionBars.menus",
        "cdm.layout" } },
    { id = "nameplates", label = "Nameplates", modules = { "Nameplates" }, pages = { "Nameplates.plates", "Nameplates.target", "Nameplates.bars",
        "Nameplates.threat", "Nameplates.cast", "Nameplates.auras", "Nameplates.friendly" } },
    { id = "alerts", label = "Buffs and alerts", modules = { "Buffs", "Procs" }, pages = { "Buffs.buffs", "Buffs.debuffs", "Buffs.categories",
        "Procs.alerts", "Procs.general", "combattext", "damage" } },
    { id = "info", label = "Minimap and info", modules = { "InfoPanel" }, pages = { "InfoPanel.map", "InfoPanel.panel", "InfoPanel.xp",
        "InfoPanel.meter", "InfoPanel.data", "InfoPanel.databar", "QoL.loot", "QoL.zone", "QoL.flight" } },
    { id = "quests", label = "Quests", modules = { "Quests" }, pages = { "Quests.tracker", "Quests.navigation", "Quests.map", "Quests.colors",
        "InfoPanel.tracker" } },
    { id = "chat", label = "Chat", modules = { "Chat" }, pages = { "Chat.chat" } },
    { id = "tooltips", label = "Tooltips", modules = { "Tooltip" }, pages = { "Tooltip.tooltip" } },
    { id = "bags", label = "Bags", modules = { "Bags" }, heading = "Windows", pages = { "Bags.bags", "Bags.bags_bank", "Bags.bags_viewer",
        "Bags.bags_categories" } },
    { id = "windows", label = "Game windows", modules = { "Skins" }, pages = { "Character.window", "NPC.window", "windows",
        "AuctionHouse.window", "AuctionHouse.trade", "AuctionHouse.prices", "Skins.skins", "Skins.rolls" } },
    { id = "automations", label = "Automations", modules = { "QoL" }, pages = { "QoL.qol", "QoL.scenes" } },
    { id = "controller", label = "Controller", pages = { "ActionBars.controller", "ActionBars.controllerhud",
        "controllerlayout", "Tooltip.controller" } },
    { id = "profiles", label = "Profiles", pages = { "profiles" } },
    { id = "plugins", label = "Plugins", pages = { "plugins" } },
    { id = "news", label = "What's new", pages = { "patchnotes" } },
    { id = "supporters", label = "Supporters", pages = { "donators" } },
}

-- Pages listed under another name than their own, where the page's own name
-- ("General", "Look") only made sense inside its module's section.
local LISTED_AS = {
    ["UnitFrames.colors"] = "Shared look",
    ["InfoPanel.panel"] = "Info panel",
    ["Procs.general"] = "Every alert",
}

-- A new page nobody listed, in a section none of whose pages are listed
-- either, still has to show somewhere.
local LAST_RESORT = "automations"

local byPage, byId = {}, {}
for _, g in ipairs(Options.GROUPS) do
    byId[g.id] = g
    for _, id in ipairs(g.pages) do byPage[id] = g end
end

-- Whether Daylight UI lists a page by this id.
function Options.IsListed(pageId) return byPage[pageId] ~= nil end

local function isPlugin(section, page)
    if section.plugin or page.owner then return true end
    local mod = page.scope and DUI:GetModule(page.scope)
    return mod ~= nil and mod.plugin ~= nil
end

-- The group a page is listed in. A page missing from the list goes where most
-- of its section's other pages are, so a page added later never vanishes.
-- A plugin's page has no group: plugins keep their own sections.
function Options.GroupOf(pageId)
    local listed, page = byPage[pageId], Options.GetPage(pageId)
    if page and page.owner then return nil end
    if listed then return listed end
    for _, s in ipairs(Options.Sections()) do
        for _, p in ipairs(s.pages) do
            if p.id == pageId then
                if isPlugin(s, p) then return nil end
                local count, best = {}, nil
                for _, other in ipairs(s.pages) do
                    local g = byPage[other.id]
                    if g then
                        count[g] = (count[g] or 0) + 1
                        if not best or count[g] > count[best] then best = g end
                    end
                end
                return best or byId[LAST_RESORT]
            end
        end
    end
end

-- The name a page is listed under (English, translated when drawn).
function Options.PageLabel(pageId)
    if LISTED_AS[pageId] then return LISTED_AS[pageId] end
    local page = Options.GetPage(pageId)
    return page and page.label
end

-- Where a page sits in the window, translated, for text that sends a player
-- there: "Group › Page", plus " · Card" when a card is named. Built from the
-- groups so the words follow the window when a page moves. nil for a page
-- that isn't registered (its module off).
function Options.Where(pageId, cardLabel)
    local page = Options.GetPage(pageId)
    if not page then return nil end
    return Options.Path({ page = page, group = cardLabel and { label = cardLabel } or nil })
end
