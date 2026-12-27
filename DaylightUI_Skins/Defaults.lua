-- Default settings for the window skins: which windows are dressed.

local _, ns = ...

ns.DEFAULTS = {
    windows = {}, -- [switch key] = true (filled from ns.SWITCHES below); false leaves that window as the game draws it
    frameStyle = DaylightUI.Style.LookDefaults(), -- borders, shadows and background, or General's (Style.LookOf)
    talkingHeadSize = "normal", -- normal | small: retail's talking head (Packs/TalkingHead.lua)
    ccAlert = true, -- the crowd control alert in Daylight UI style; off = the game's own (Packs/LossOfControl.lua)
    breathSlant = true, -- angled right end on the breath bar; off = straight (Packs/Breath.lua)
    -- Its left end angled too, and either end flipped (bottom corner out), each on its own.
    breathSlantLeft = false, breathUnder = false, breathUnderLeft = false,
    -- How far the breath bar's and the boss timer bars' angled ends lean: the
    -- cut's width as a share of the bar's height (Skins.BarSlant).
    barSlant = 0.6,
    mapReveal = false, -- dim the world map's unexplored areas (MapReveal.lua)
    mapLogBeside = true, -- when maximized, open the quest list beside the map instead of shrinking it
    mapRevealDim = 0.6, -- brightness of the unexplored areas
    mapLevels = true, -- the hovered zone's level range after its name (MapLevels.lua)
    mapDungeons = true, -- world map pins (MapPins.lua): dungeon and raid entrances
    mapFlights = true,        -- your faction's flight masters
    mapTravel = true,         -- boats and zeppelins
    mapFlightsAll = false, -- the other faction's flight masters too
    mapPinScale = 1, -- pin size
    mapPinAlpha = 1, -- pin opacity
    addonSkins = {}, -- [switch key] = true (filled by Engine.AddonSwitch); false leaves that addon unskinned
    windowScales = {}, -- [game window name] = scale set with Ctrl + mouse wheel (WindowScale.lua)
    windowSpots = {}, -- [game window name] = dragged position (WindowMove.lua)
    rolls = {
        enabled = true,       -- Daylight UI's own roll window; off = the game's popups (Rolls/)
        popups = true,        -- with the window off, the game's popups in Daylight UI style; off = as the game draws them
        linger = 5,           -- seconds a result stays up
        holdOnHover = true,
        maxShown = 4,
        grow = "up",          -- up | down from the Loot Rolls handle
        width = 260,
        spacing = 6,
        buttonSize = 24,
        buttonWords = true,
        icons = "daylight",   -- daylight | game
        showPass = true,
        twins = true,
        timerText = true,
        qualityLine = true,
        winShine = true,
    },
}

-- One switch per game window (setting windows.<key>). skins = the Engine keys it
-- covers, card = its card on the options page, was = the group switch it was part
-- of up to 2.8.2. The crowd control alert and the loot rolls have their own switches.
ns.SWITCHES = {
    { key = "flight", card = "windows", was = "npc", label = "Flight map", skins = { "flightmap", "taxi" } },
    { key = "books", card = "windows", was = "npc", label = "Books and letters", skins = { "itemtext" } },
    { key = "tabard", card = "windows", was = "npc", label = "Tabard designer", skins = { "tabard" } },
    { key = "petition", card = "windows", was = "npc", label = "Guild charter", skins = { "petition" } },
    { key = "registrar", card = "windows", was = "npc", label = "Guild registrar", skins = { "registrar" } },
    { key = "stable", card = "windows", was = "npc", label = "Pet stable", skins = { "stable" } },
    { key = "calendar", card = "windows", was = "social", label = "Calendar", skins = { "calendar" } },
    { key = "trade", card = "windows", was = "social", label = "Trade window", skins = { "trade" } },
    { key = "guildbank", card = "windows", was = "social", label = "Guild bank", skins = { "guildbank" } },
    { key = "collections", card = "windows", was = "collections", label = "Collections window", skins = { "collections" } },
    { key = "achievements", card = DaylightUI.ForGame("windows", "replaced"), was = "collections", label = DaylightUI.ForGame("Achievements", "Game's achievements window"), skins = { "achievements" } },
    { key = "journal", card = "windows", was = "collections", label = "Dungeon journal", skins = { "journal" } },
    { key = "dressup", card = "windows", was = "collections", label = "Dressing room", skins = { "dressup", "sidedressup" } },
    { key = "map", card = "windows", was = "system", label = "World map window", skins = { "worldmap" } },
    { key = "professionsbook", card = "windows", was = "system", label = "Professions book", skins = { "professionsbook" } },
    { key = "loot", card = "windows", was = "system", label = "Loot window", skins = { "loot" } },
    { key = "socketing", card = "windows", was = "system", label = "Gem socketing", skins = { "socketing" } },
    { key = "itemupgrade", card = "windows", was = "system", label = "Item upgrade window", skins = { "itemupgrade" } },
    { key = "scrapper", card = "windows", was = "system", label = "Scrapper", skins = { "scrapper" } },
    { key = "gamemenu", card = "popups", was = "system", label = "Game menu", skins = { "gamemenu" } },
    { key = "addons", card = "popups", was = "system", label = "Addon list", skins = { "addons" } },
    { key = "macros", card = "popups", was = "system", label = "Macro window", skins = { "macros" } },
    { key = "clock", card = "popups", was = "system", label = "Clock window", skins = { "clock" } },
    { key = "popupmenus", card = "popups", was = "system", label = "Right-click menus", skins = { "popupmenus" } },
    { key = "popups", card = "popups", was = "system", label = "Confirmation pop-ups", skins = { "popup1", "popup2", "popup3", "popup4" } },
    { key = "rolecheck", card = "popups", was = "system", label = "Role check", skins = { "rolepoll", "rolecheck" } },
    { key = "readycheck", card = "popups", was = "system", label = "Ready check", skins = { "readycheck" } },
    { key = "stacksplit", card = "popups", was = "system", label = "Stack split box", skins = { "stacksplit" } },
    { key = "loottoast", card = "popups", was = "system", label = "Loot notices", skins = { "loottoast" } },
    { key = "bntoast", card = "popups", was = "system", label = "Battle.net notices", skins = { "bntoast" } },
    { key = "layering", card = "popups", was = "system", label = "Layering notice", skins = { "layering" } },
    { key = "breath", card = "popups", was = "system", label = "Breath bar style", skins = { "breath" } },
    { key = "gamepad", card = "popups", was = "system", label = "Controller button hints", skins = { "gamepadlegend" } },
    { key = "groupfinder", card = "replaced", was = "social", label = "Game's group finder", skins = { "groupfinder" } },
    { key = "mail", card = "replaced", was = "social", label = "Game's mailbox", skins = { "mail", "openmail" } },
    { key = "friends", card = "replaced", was = "social", label = "Game's friends window", skins = { "socialui" } },
    { key = "guild", card = "replaced", was = "social", label = "Game's guild window", skins = { "communities", "communitiesguildlogframe", "communitiesguildtexteditframe", "communitiesguildnewsfiltersframe" } },
    { key = "character", card = "replaced", was = "system", label = "Game's character window", skins = { "character" } },
    { key = "inspect", card = "replaced", was = "system", label = "Game's inspect window", skins = { "inspect" } },
    { key = "spellbook", card = "replaced", was = "system", label = "Game's spellbook", skins = { "playerspells" } },
    { key = "professions", card = "replaced", was = "system", label = "Game's profession window", skins = { "professions" } },
    { key = "auction", card = "replaced", was = "system", label = "Game's auction house", skins = { "auction" } },
    { key = "legacy", card = "replaced", was = "collections", label = "Game's Legacy window", skins = { "legacy" } },
    { key = "quest", card = "replaced", was = "npc", label = "Game's quest window", skins = { "game:quest" } },
    { key = "gossip", card = "replaced", was = "npc", label = "Game's talk window", skins = { "game:gossip" } },
    { key = "vendor", card = "replaced", was = "npc", label = "Game's vendor window", skins = { "game:merchant" } },
    { key = "trainer", card = "replaced", was = "npc", label = "Game's trainer window", skins = { "trainer" } },
}
ns.SWITCH_OF = {} -- [skin key] = switch key
for _, s in ipairs(ns.SWITCHES) do
    ns.DEFAULTS.windows[s.key] = true
    for _, skin in ipairs(s.skins) do ns.SWITCH_OF[skin] = s.key end
end

-- Four group switches became one per window. A group that was off turns each of
-- its windows off, and the old setting goes so turning one on again lasts.
-- p is a profile's data { modules = {...} }, full or only what differs from the defaults.
function ns.UpgradeSwitches(p)
    local db = type(p) == "table" and type(p.modules) == "table" and p.modules.Skins
    if type(db) ~= "table" or type(db.packs) ~= "table" then return end
    local packs = db.packs
    db.packs = nil
    for _, s in ipairs(ns.SWITCHES) do
        if packs[s.was] == false then
            if type(db.windows) ~= "table" then db.windows = {} end
            db.windows[s.key] = false
        end
    end
    if packs.system == false then
        db.ccAlert = false
        if type(db.rolls) ~= "table" then db.rolls = {} end
        db.rolls.popups = false
    end
end
DaylightUI.DB.RegisterUpgrade(ns.UpgradeSwitches)
