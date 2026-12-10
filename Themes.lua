-- Themes: a whole look under one name. A theme pack is a small add-on that
-- registers its theme here as it loads; the player picks its card in General >
-- Appearance. The profile then remembers the theme (DB.lua): every look setting
-- the player hasn't changed follows it, also when the pack changes later, and
-- anything they did change stays theirs. No theme is Daylight UI's own look.
--
-- DaylightUI.Themes.Register("Dusk", {
--     label = "Dusk", desc = "Indigo frames and a soft sunset sweep.", version = 1,
--     settings = { borderPx = 3, font = "barlow" },                 -- General's look settings
--     modules = { UnitFrames = { ["player.height"] = 40 } },         -- a module's, by dotted path
--     palette = { ["ink.label"] = { 0.78, 0.66, 0.85 } },            -- colors, by palette role
-- })

local _, DUI = ...
local L = DUI.L

local Themes = {}
DUI.Themes = Themes

local themes, order = {}, {}

-- What a theme may NOT set, by scope: where things sit and how the UI behaves
-- stay the player's. Everything else a scope saves is look, and a theme's.
-- names = a setting by its own name wherever it sits in the scope, under =
-- everything below that table, paths = that one setting.
local OUT = {
    ActionBars = {
        names = "autoPage cooldownX cooldownY cooldowns costPos costX costY countPos countX countY"
            .. " keybindPos keybindX keybindY macroX macroY microMenuCorner prowlBar rankUp sets skinMenus tooltips"
            .. " totemTimers totemTimersTimePos vertical",
    },
    AuctionHouse = {
        names = "askAbove askHigh bagClick chatPosts dealBelow enabled hours keepDays openOn scale undercut"
            .. " undercutAhead undercutPct",
    },
    Bags = {
        names = "autoRepair autoStack enabled itemTreeKeep listDesc listSort lockSets markCheapJunk"
            .. " recentInGroup recentMinutes repairGuild scale sellJunk shardsKeep shardsKeepRaid sortToEnd stackShards",
    },
    Book = {
        names = "enabled fightBook hideLowRanks hidePassives masterSpot scale",
    },
    Buffs = {
        names = "attach attachY bag bagBelow bagTimer blessings borderShiftX borderShiftY bossOnly camp"
            .. " censer consolidateOnlyGroup consolidateOnlyRaid countX countY cursor cursorCombat demon enabled filter"
            .. " gather gatherClassTrack grow growLeft hideBlizzardFrames hideList hunterTracking imbue lowRank mageArmor"
            .. " maxTime mine nameAnchor nameX nameY nextCustomId oil onlyList open_world others picker sacrifice separate"
            .. " sortOrder statBelow statLowRank strata stronger timePos tooltips treasure weaponBelow wellFed wellFedBelow"
            .. " when",
        under = "overrides settings.reminder.raid.on",
    },
    Character = {
        names = "enabled repairAt scale statsOpen",
    },
    Chat = {
        names = "alertName alertWords align arrowHistory awayOn awayText awayWhen boxInputAt cardAt history"
            .. " historyLines historyLogout idleAfter ignoreGains inputAt lineTime linkTooltipCompare linkTooltipDelay"
            .. " linkTooltipSpot linkTooltips links locked previewTime sideAlign sideHides spamAds spamRepeats spamWords"
            .. " whisperSide whisperTabs whispersIn worldChannelsFirst",
    },
    GroupFinder = {
        names = "activitySort enabled inviteMessage playstyle scale soloSort whisperLog",
    },
    Guild = {
        names = "enabled scale",
    },
    InfoPanel = {
        names = "at auto belowRows channel clickThrough detached enabled focus gameBar inCombat inGroup"
            .. " inInstance meterSide mode onInstance onJoin ownFade session target tipSide useServer volumeChannel",
        under = "meters",
    },
    Inspect = {
        names = "enabled scale",
    },
    Legacy = {
        names = "enabled scale",
    },
    Mailbox = {
        names = "enabled scale",
    },
    NPC = {
        names = "acceptKey enabled fadeUI keys popupKeys scale trainer vendor",
    },
    Nameplates = {
        names = "barWhen buffGrow buffSpot buffX buffY castIconPos castX castY ccSpot ccX ccY comboPosition"
            .. " debuffGrow debuffSpot debuffX debuffY defensiveSpot defensiveX defensiveY dotSkullPos dotSkullX dotSkullY"
            .. " enabled executeIconPos executeIconX executeIconY executePct groupFocus groupOnly hideInInstance kickedByPos"
            .. " levelPos levelX levelY markerPos markerX markerY maxBuffs maxDebuffs maxMyBuffs mobTargetPos mobTargetX"
            .. " mobTargetY myBuffGrow myBuffSpot myBuffX myBuffY namePos nameX nameY offsetY percentPos percentX percentY"
            .. " pos questPos questX questY rangeFade stackFriendly stacking threat threatPctPos threatPctX threatPctY"
            .. " threatSolo x y",
        paths = "execute",
    },
    Procs = {
        names = "enabled",
    },
    Professions = {
        names = "enabled profitPrices scale",
    },
    QoL = {
        names = "afkScreen autoDelete bgChipSeconds brewScene cameraZoom campfire campfireAll campfireChat"
            .. " campfireRest cursorRing cursorRingWhen fastLoot fishClick fishScene flightTime flightTimer forgeScene"
            .. " hideTutorials keepTracking lastLight levelUp lootFeed lootFeedGrow lootFeedHold lootFeedMax lootFeedQuality"
            .. " questAccept questTurnIn quietErrors repBanner sewingScene skipCinematics skipGossip sleepingBag trainAll"
            .. " workshopScene zoneTitle zoneTitleHold",
    },
    Quests = {
        names = "fightFade fightFocus filter foldReady growUp hereFirst hideDone instances itemSide journal"
            .. " journalHereFirst journalSort journalTipBeside matchMap progressHold questParty readyLast rowTips sort"
            .. " tracker",
        under = "clicks",
        paths = "progress",
    },
    Skins = {
        names = "ccAlert enabled grow holdOnHover linger mapLogBeside mapReveal popups",
        under = "addonSkins windows",
    },
    Social = {
        names = "enabled scale",
    },
    Tooltip = {
        names = "anchor compareItems cursorX cursorY fadeOut hideBobber hideInCombat padCorner pillKey",
        under = "addonAdapters",
    },
    UnitFrames = {
        names = "align alphaGroup anchor at attach boss buffFilter buffGrow buffHide buffOnly buffSpot"
            .. " buffTips buffWhich buffX buffY comboX comboY crestPos crestX crestY debuffBoss debuffFilter debuffGrow"
            .. " debuffHide debuffMaxTime debuffOnly debuffSpot debuffTips debuffWhich debuffX debuffY detach direction"
            .. " dispelOnlyMine dispelPos dispelX dispelY enabled follow from furor groupOwn groups grow growCenter growLeft"
            .. " growUp happinessSide happinessSpot happinessX happinessY healthTextPos healthTextX healthTextY hide"
            .. " hideSelf inCast insideTextX insideTextY kickedByPos leaderHideInCombat leaderPos leaderX leaderY levelPos"
            .. " levelX levelY markerPos markerX markerY maxBuffs maxDebuffs maxOtherDebuffs maxTime mode nameAlign namePos"
            .. " nameX nameY only opens ownSpot portraitAt portraitIconsStay portraitOwnFade portraitX portraitY pos powerAt"
            .. " powerOwnFade powerTextPos powerTextX powerTextY readyPos readyX readyY restPos restX restY rezPos rezX rezY"
            .. " roleHideDamage roleHideInCombat rolePos roleX roleY shortTimers side sortBy spell spells spot strata"
            .. " summonPos summonX summonY threatTagAt threatTagX threatTagY tooltips visibility what which x y",
    },
    general = {
        names = "align enabled fadeIn fadeOnFlight fadeOpenWorldOnly fontScale gridSnap hidePTRButton life"
            .. " magnet on padFeatures padLootHigh power rpNames scale sounds stream warnAt",
        under = "lastNames",
        paths = "motion",
    },
}
for _, o in pairs(OUT) do
    for field, list in pairs(o) do
        local set = {}
        for word in string.gmatch(list, "%S+") do set[word] = true end
        o[field] = set
    end
end

local function str(v) return type(v) == "string" and v ~= "" and v or nil end
local function say(fmt, ...) DUI.Print(string.format(fmt, ...)) end

-- Whether a theme may set this setting. scope is "general" or a module's name.
function Themes.Allowed(scope, path)
    local dotted = "." .. path
    -- A fade table is how an area hides, and bar paging is what a key does.
    if string.find(dotted, "%.fade%.") or string.find(dotted, "Fade%.") or string.find(dotted, "%.paging%.") then
        return false
    end
    local o = OUT[scope]
    if not o then return true end
    if o.paths and o.paths[path] then return false end
    if o.names and o.names[string.match(path, "[^%.]+$")] then return false end
    if o.under then
        local at = 1
        while true do
            local dot = string.find(path, ".", at, true)
            if not dot then break end
            if o.under[string.sub(path, 1, dot - 1)] then return false end
            at = dot + 1
        end
    end
    return true
end

-- A theme's value checked against the setting's default: the same kind, a
-- known font. Returns the value to use, or nil and why.
local function checked(path, value, default)
    if default == nil then return nil, L["no such setting"] end
    if type(value) ~= type(default) then return nil, L["not the right kind of value"] end
    if type(default) == "table" and not DUI.DB.ThemeAtom(default) then return nil, L["not the right kind of value"] end
    if string.match(path, "[^%.]+$") == "font" and type(value) == "string"
        and not (DUI.Style.FONTS[value] or (DUI.Media and DUI.Media.SharedName(value))) then
        return nil, L["no such font"]
    end
    return DUI.DB.Copy(value)
end

-- A theme's list for one scope as a table shaped like the settings. A setting
-- is named by its dotted path, or sits inside tables the way it is saved.
local function partOf(name, scope, list, defaults)
    local part = {}
    local label = scope == "general" and "" or (scope .. " ")
    local function take(path, value)
        local default = DUI.DB.GetPath(defaults, path)
        if type(value) == "table" and type(default) == "table" and not DUI.DB.ThemeAtom(default) then
            for k, v in pairs(value) do
                if str(k) then take(path .. "." .. k, v) end
            end
        elseif not Themes.Allowed(scope, path) then
            say(L["%s: a theme can only set look settings, not %s."], name, label .. path)
        else
            local ok, why = checked(path, value, default)
            if ok == nil then say(L["%s: the theme's %s was left out: %s."], name, label .. path, why)
            else DUI.DB.SetPath(part, path, ok) end
        end
    end
    for path, value in pairs(type(list) == "table" and list or {}) do
        if str(path) then take(path, value) end
    end
    return part
end

local function generalPart(name, spec)
    local part = partOf(name, "general", spec.settings, DUI.DB.GENERAL_DEFAULTS)
    if type(spec.palette) == "table" then
        local colors = {}
        for id, c in pairs(spec.palette) do
            if str(id) and DUI.Palette.Valid(c) then colors[id] = DUI.DB.Copy(c)
            else say(L["%s: the theme's %s was left out: %s."], name, tostring(id), L["not a color"]) end
        end
        if next(colors) then part.palette = colors end
    end
    return part
end

local function modulePart(theme, scope, defaults)
    local list = type(theme.modules) == "table" and theme.modules[scope]
    if type(list) ~= "table" then return nil end
    return partOf(theme.name, scope, list, defaults)
end

-- What a theme says for a scope, and whether the theme is known at all (DB.lua
-- asks as it fills a profile).
function Themes.Part(key, scope)
    local t = themes[key]
    if not t then return nil, false end
    if scope == "general" then return t.general, true end
    local defaults = DUI.DB.Defaults(nil, scope)
    if not defaults then return nil, true end
    if t.parts[scope] == nil or t.partsFor[scope] ~= defaults then
        t.parts[scope] = modulePart(t, scope, defaults) or false
        t.partsFor[scope] = defaults
    end
    return t.parts[scope] or nil, true
end
DUI.DB.ThemePart = Themes.Part

-- Tells everything that draws about the settings a sync wrote. Before login
-- nothing is built yet, so there is nobody to tell.
local function announce(changes)
    if not DUI.loggedIn then return end
    DUI.Batch(function()
        for _, c in ipairs(changes) do
            local plain = true
            for _, k in ipairs(c.path) do
                if type(k) ~= "string" or string.find(k, ".", 1, true) then plain = false end
            end
            if plain then
                local path = table.concat(c.path, ".")
                DUI:Set(c.scope, path, DUI:Get(c.scope, path))
            end
        end
    end)
    DUI.NotifyStyleChanged()
end

-- A theme's own images and sounds, by the Daylight UI file each one replaces:
-- art = { ["emblem.png"] = "Interface\\AddOns\\MyPack\\Media\\emblem.png" }.
local function artOf(name, spec)
    if type(spec.art) ~= "table" then return nil end
    local map = {}
    for file, path in pairs(spec.art) do
        if str(file) and str(path) then map[DUI.MEDIA .. file] = path
        else say(L["%s: the theme's %s was left out: %s."], name, tostring(file), L["not the right kind of value"]) end
    end
    return next(map) and map or nil
end

-- The file to draw or play for one of Daylight UI's: the theme's own when the
-- profile is on a theme that brings one, else the same path back. Everything
-- that sets a texture passes its file through here, so it also gets game
-- icons, numbers and, in a fight, secret values: those go straight back.
function DUI.Art(path)
    if issecretvalue and issecretvalue(path) then return path end
    if type(path) ~= "string" then return path end
    local t = themes[DUI.DB.Active().theme]
    local art = t and t.art
    return art and art[path] or path
end

local function sync()
    local changes = {}
    DUI.DB.SyncActiveTheme(function(scope, path) changes[#changes + 1] = { scope = scope, path = path } end)
    if #changes > 0 then announce(changes) end
end

-- Registers a theme, or replaces one already registered under key. spec:
-- label, desc, version, owner (who made it; none for Daylight UI's own),
-- preview (a picture for its card), settings, modules, palette, art. A profile
-- already on this theme takes its new values at once.
function Themes.Register(key, spec)
    if not str(key) or key == "daylight" or type(spec) ~= "table" or not str(spec.label) then
        say(L["%s: a theme needs a key, a label and its settings."], str(spec and spec.owner) or tostring(key))
        return false
    end
    local name = str(spec.owner) or spec.label
    if not themes[key] then order[#order + 1] = key end
    local t = { key = key, name = name, label = spec.label, desc = str(spec.desc), owner = str(spec.owner),
                preview = str(spec.preview), version = spec.version, modules = spec.modules,
                parts = {}, partsFor = {} }
    t.general = generalPart(name, spec)
    t.art = artOf(name, spec)
    themes[key] = t
    if DUI.DB.Active().theme == key then sync() end
    DUI.Fire("ThemesChanged")
    return true
end

function Themes.Get(key) return themes[key] end

-- Every theme a player can pick, Daylight UI's own first: { key, label, desc, owner }.
function Themes.List()
    local out = { { key = "daylight", label = "Daylight" } }
    for _, k in ipairs(order) do
        local t = themes[k]
        out[#out + 1] = { key = k, label = t.label, desc = t.desc, owner = t.owner }
    end
    return out
end

-- The active profile's theme: its key, or nil on Daylight UI's own look. A
-- profile can name a theme whose pack isn't loaded.
function Themes.Current() return DUI.DB.Active().theme end

-- Puts the active profile on a theme (nil: Daylight UI's own look). Settings
-- the player changed stay. Pieces built once (sizes, images) show after a
-- reload, which the Themes row asks for. false for an unknown theme.
function Themes.Use(key)
    if key == "daylight" then key = nil end
    if key ~= nil and not themes[key] then return false end
    DUI.DB.Active().theme = key
    DUI.DB.Keep()
    sync()
    DUI.Fire("ThemeApplied", key or "daylight")
    return true
end
