-- The Daylight Special: a ready-made profile that is a whole setup of its own,
-- not DPS/Tank with a few changes. Your portrait sits between the two action
-- bars, you and your target meet over it, and the bars and your frame fade
-- between fights.
--
-- Only what differs from the defaults is listed. The spots and the Edit Mode
-- layout were made on the screen in "screen" and are fitted to the player's
-- (Profiles.Fit), the way a shared profile is.

local _, DUI = ...
local Profiles = DUI.Profiles

Profiles.PRESETS["Daylight Special"] = {
    ActionBars = {
        barLooks = { cdm = { glowPart = "off" } },
        bars = {
            bar2 = { fade = { delay = 2, mode = "ooc" } }, bar5 = { fade = { delay = 2 } },
            bar6 = { fade = { delay = 2, mode = "float" } }, bar7 = { fade = { delay = 2, mode = "float" } },
            bar8 = { fade = { delay = 2, mode = "float" } },
            left = { fade = { delay = 2, mode = "never", target = false }, visible = "hidden" },
            main = { fade = { delay = 2, mode = "ooc" } }, pet = { fade = { delay = 2, mode = "ooc" } },
            possess = { fade = { delay = 2, mode = "float" } }, right = { fade = { delay = 2, target = false } },
            stance = { fade = { delay = 2, mode = "ooc" } }, totem = { fade = { delay = 2 } },
        },
        barsUpgrade = 5, cdmGlow = "comet",   -- made after step 5: the pop-up panel keeps its default (on)
        look = {
            back = true, border = 2, borderColor = "custom", borderCustom = { 0, 0, 0 }, checkedBorder = true,
            glow = false, macroNames = false,
        },
        spotsConverted = true,
    },
    AuctionHouse = { tooltipDisenchant = false },
    Bags = {
        bankLook1 = true, combineStacks = false, emptySlots = "grouped", listSort = "level", questDone = false,
        recentMinutes = 3, removedGroups = { recent = true },
    },
    Book = { scale = 0.9 },
    Buffs = {
        settings = {
            fade = { delay = 2 }, reminder = { raid = { others = false }, self = { gather = true }, solo = true },
        },
        solidBorders = true,
    },
    Character = { scale = 0.8 },
    Chat = {
        bubbleSize = 10, frameStyle = { global = false }, height = 287, hides = "always", linkTooltips = false,
        locked = true, look = { global = false }, matchInfo = false, sideAlign = "right", sideAlpha = 1,
        sideAlphaOwn = true, sideHeight = 199, sideHides = "always", sideWidth = 246, tabDots = false,
        textSize = 14,
    },
    GroupFinder = { scale = 0.85 },
    InfoPanel = {
        databar = { fade = { mode = "always" }, look = { global = false, windowAlpha = 0.45 }, widthPct = 54 },
        fade = { alpha = 0.5, delay = 1.5 },
        map = { clock = { textSize = 10, twentyFour = false }, meterSide = "left", size = 252 },
        meter = {
            enabled = false, fade = { delay = 10, mode = "ooc" }, header = "hover", icons = "none", ownFade = true,
        },
        meters = {
            next = 7, order = { "w5" },
            windows = {
                w5 = {
                    angled = false, gradient = false, icons = "none", kind = "meter", preset = "damage",
                    rowHeight = 20, showShare = false, width = 247,
                },
            },
        },
        orbs = { color = "accent" }, threat = { enabled = false, fade = { mode = "float" } },
        xp = {
            bankedColor = { 0.2392, 0.3725, 0.2392 }, matchBars = false,
            shell = { borderPx = 0, cornerPx = 0, shadowPx = 0 }, showPercent = true, width = 895,
        },
    },
    Inspect = { scale = 0.8 },
    Nameplates = {
        buffSpot = "outbottomleft", buffX = 22, buffY = -20, castKickMark = true, defensives = false,
        eliteDragon = false, execute = "auto", executeAccent = false, executeColor = { 0, 0, 0 },
        executeGlow = true, executeRestStrength = 0.45, executeSpark = true, executeStrength = 0.5,
        executeStyle = "bar", executeTexture = "stripes",
        frameStyle = {
            borderColor = "custom", borderCustom = { 0, 0, 0 }, borderPx = 2, global = false, glow = "soft",
            glowAlpha = 0.4, glowColor = "accent", glowPx = 6, heavyBorder = false, shadowAlpha = 0.4,
            shadowPx = 10, sized = true,
        },
        friendly = { classIconScale = 1.75, classIconSize = 32, level = true }, healthColor = "class",
        minionStyle = "bar", offsetY = -50, plateGlow = { glowPart = "off" }, questBar = true,
        questColor = { 0.8588, 0.4157, 0.949 }, slant = false, targetCircle = true, targetLight = "comet",
        targetOutline = { 0.7216, 0.7098, 0.7216 }, threat = true,
    },
    Procs = { enabled = false },
    QoL = {
        cameraZoom = 2, cursorRingAlpha = 1, cursorRingFlash = false, fishClick = true, lootFeed = false,
        lootFeedFade = { delay = 10, mode = "float" }, lootFeedRight = false, lootFeedSkills = false,
        lootFeedStyle = "log", lootSparkles = true, objectGlowHeight = 135, zoneTitleGem = true,
    },
    Quests = {
        box = true, compact = true, fade = { alpha = 0.5, delay = 1.5 }, foldReady = true, instances = "none",
        maxHeight = 400, media = { progress = "glass", progressBack = "glass" }, progressHold = 3.6,
        progressScale = 1.3, questLevels = true, rowTips = false, sizes = { zone = 14 }, sort = "ready",
    },
    Skins = { mapReveal = true, mapScale = 1.05, windowScales = { GameMenuFrame = 0.7 } },
    Social = { scale = 0.85 },
    Tooltip = {
        frameStyle = { glowPart = "off" }, healthBar = false,
        layout = { mob = "quests|facts,target|health|addons" }, questBars = false, style = "verysimple",
        tipUpgrade = 2,
    },
    UnitFrames = {
        arena = {
            barFx = { health = { style = "flow" }, power = { style = "flow" } }, portraitRingLine = false,
            portraitRingWidth = "thin",
        },
        casts = {
            channelTicks = true, customGradient = { c1 = { 0.4941, 0.8196, 0.8 }, count = 2 },
            fill = "customGradient", flash = false, instant = true, kickMark = true, kickStyle = "fizzle",
            kickedByPos = "below",
        },
        colors = {
            absorbColor = { 0.4627, 0.6353 }, backBrightness = 0.25, healAbsorbColor = { 0.3137, 0.6, 0.9294 },
            healStyle = "glow", health = "class", name = "class", overshieldPaint = "custom", power = "type",
            rageBattle = { 0.949, 0.5804, 0 }, rageBerserker = { [2] = 0, [3] = 0.0392 }, rageStance = true,
        },
        focus = {
            barFx = { health = { style = "flow" }, power = { style = "flow" } }, fade = { delay = 2 },
            portraitRingLine = false, portraitRingWidth = "thin",
        },
        focusCastbar = { barFx = { style = "flow" } },
        focustarget = { barFx = { health = { style = "flow" }, power = { style = "flow" } } }, groupFrames = 33,
        leader = { slim = true }, look = { slant = 1 },
        party = {
            auras = {
                buffs = {
                    perRow = 6, spacing = 0, swipe = true, timers = false, tooltips = true, which = "mine", x = -1,
                    y = 2,
                },
                cc = { max = 2, size = 32, spot = "outright", swipe = true, timeSize = 15, x = 3, y = 15 },
                debuffs = {
                    countSize = 16, hide = "none", max = 5, perRow = 2, rows = 4, size = 21, spacing = 0,
                    spot = "outright", swipe = true, timers = false, x = 7, y = -1,
                },
            },
            barFx = { power = { speed = 0.5, strength = 0.5 } }, fade = { delay = 2 },
            glowPortrait = { glowAlpha = 0.8, glowColor = "unit", glowPart = "soft", glowPx = 10 },
            groupSpacing = 45, growUp = true, healthTextPos = "center", healthTextY = 3, height = 36,
            hideFullHealth = true, iconBorder = { px = 1 }, leaderHideInCombat = true, leaderPos = "topleft",
            leaderPx = 16, leaderX = -17, leaderY = 3, levelPos = "left", levelSpotOld = true, levelX = -7,
            nameColor = "white", nameLimitLen = 9, nameOnBar = true, namePos = "center", percentColor = "class",
            portraitLook = "classic", portraitRing = "light", portraitRingLine = false, portraitRingWidth = "none",
            portraitScale = 0.8, portraitShade = false, portraitShadowFixed = true, powerHeight = 2,
            readyPos = "top", readySize = 25, readyX = -1, readyY = 13, rezPos = "topright", rezSize = 29,
            rezX = 17, rezY = 15, rolePos = "bottomright", roleSize = 18, roleX = 11, roleY = -13,
            shell = { borderPx = 7, cornerPx = 10, shadowPx = 3 }, showLevel = false, showMarker = false,
            showPercent = false, showPvP = false, showThreat = false, slant = false, spacing = 15,
            summonPos = "left", summonSize = 29, summonX = 2, summonY = 1,
            tab = { at = "middle", own = true, slant = "on", width = "fixed", widthPx = 100, x = -9, y = -74 },
            tabHeight = 20, targetMark = false, width = 104,
        },
        partyCastbar = { barFx = { style = "flow" }, enabled = false, time = { show = false } },
        partyPet = {
            barFx = { health = { style = "flow" }, power = { style = "flow" } }, height = 20, showName = false,
            showPower = false, spot = "left", width = 40, x = 2, y = 1,
        },
        partyTarget = { barFx = { health = { style = "flow" }, power = { style = "flow" } } },
        partyText = { big = 24, name = 14 },
        personal = {
            auras = { buffGrow = "center", debuffGrow = "center" },
            barFx = { health = { strength = 0.65, style = "cinders" }, power = { style = "pixelblaze" } },
            colorHealth = "daylight", colorPower = "type", fade = { mode = "float" }, followX = 0,
            followY = -240.1775, height = 16, lean = 0.27, media = { health = "silk", powerBack = "glass" },
            ownAngle = true, powerHeight = 11, powerTextSize = 20, shell = { borderPx = 4 }, showPowerText = true,
            slant = false, width = 190, y = -151,
        },
        pet = {
            barFx = { health = { style = "flow" }, power = { style = "flow" } },
            fade = { delay = 2, mode = "float" },
        },
        player = {
            barFx = {
                health = { colorA = { 0.2941, 0.5294, 1 }, speed = 0.55 },
                power = { speed = 0.95, style = "embers" },
            },
            colorPower = "type", colorPowerGradient = { count = 2 }, costAlpha = 0.3,
            fade = { delay = 2, mode = "float" },
            glowPortrait = { glowAlpha = 0.7, glowColor = "accent", glowPart = "soft", glowPx = 20 },
            healthText = "full", height = 40, lean = 0.2, levelPos = "left", levelSpotOld = true,
            media = { health = "daylight", healthBack = "daylight" }, nameColor = "white", nameOnBar = true,
            namePos = "center", ownAngle = true, percentColor = "custom", portraitAt = "free",
            portraitLook = "bare", portraitRing = "dark", portraitRingLine = false, portraitRingWidth = "none",
            portraitScale = 1.05, portraitShade = false, portraitShadowFixed = true,
            powerFade = { delay = 2, empty = true, full = true, target = true, targetEnemy = true },
            powerHeight = 7, powerOwnFade = true, powerSlant = false, powerTextY = -1, powerWidth = 201,
            shell = { borderPx = 7, cornerPx = 10, glow = "soft", glowColor = "daylight", shadowPx = 3 },
            showPowerText = true, showPvP = false, showResting = false, showThreat = false, slant = false,
            tab = { borderPx = 13, cornerPx = 10, own = true, x = -10, y = -10 }, tabHeight = 18,
            threatGlow = true, threatRingGlow = true, width = 250,
        },
        playerAuras = {
            buffFilter = "mine", buffSize = 26, buffY = 2, buffs = true, debuffGrow = "right",
            iconBorder = { glowPart = "off" },
        },
        playerCastbar = {
            barFx = { style = "embers" }, borderOutside = true, height = 15, lean = 0.45, slant = false,
            strata = "HIGH", width = 201,
        },
        playerText = { name = 16, percent = 8, power = 13 },
        portraits = {
            classIcons = {
                DRUID = "spec:104", HUNTER = "spec:253", MAGE = "spec:63", PALADIN = "spec:66",
                PRIEST = "spec:257", ROGUE = "spec:259", SHAMAN = "spec:264", WARLOCK = "spec:265",
                WARRIOR = "spec:72",
            },
            icons = "daylightbare", npcLook = "daylightbare",
        },
        raid = {
            auras = {
                buffs = {
                    max = 3, perRow = 3, size = 10, spacing = 0, spot = "topleft", tooltips = true, which = "mine",
                    x = 3, y = 7,
                },
                cc = { show = false }, debuffs = { show = false },
            },
            dispelPos = "right", dispelSize = 24, dispelX = -4, fade = { delay = 2 }, groupSpacing = 6, groups = 4,
            healthTextPos = "center", healthTextY = 5, height = 36, hideFullHealth = true, iconBorder = { px = 1 },
            nameColor = "white", namePos = "center", predictHeals = false, readyX = -2, rezPos = "right",
            rezX = -2, rezY = 1,
            shell = {
                borderPx = 8, cornerPx = 8, glowAlpha = 0.45, glowColor = "unit", glowPart = "soft", glowPx = 10,
            },
            showLeader = false, showMarker = false, sortBy = "grouprole", spacing = 4, summonPos = "right",
            summonX = -2, summonY = -1, width = 77,
        },
        raid40 = {
            auras = {
                buffs = {
                    max = 3, perRow = 3, size = 10, spacing = 0, spot = "topleft", tooltips = true, which = "mine",
                    x = 3, y = 7,
                },
                cc = { show = false }, debuffs = { show = false },
            },
            dispelOnlyMine = false, dispelPos = "right", dispelSize = 24, dispelX = -4, follow = false,
            healthTextPos = "center", healthTextY = 5, height = 20, hideFullHealth = true, iconBorder = { px = 1 },
            namePos = "bottom", nameY = -9, own = true, ownSpot = true, privateAuras = false, readyX = -2,
            rezPos = "right", rezX = -2, rezY = 1,
            shell = { borderCustom = { 0, 0, 0 }, borderPx = 1, own = true }, showDispel = false, showName = false,
            showPower = false, summonPos = "right", summonX = -2, summonY = -1, width = 45,
        },
        raid40Text = { migrated = true, name = 13, percent = 20 },
        raidText = { migrated = true, name = 9, percent = 20 },
        swing = {
            barFx = { style = "comet" },
            bars = {
                main = { height = 15, lean = 0.45, width = 200 },
                off = {
                    height = 13, slant = true, slantLeft = true, slantUnder = true, slantUnderLeft = true,
                    width = 109,
                },
            },
            height = 13, shell = { borderPx = 4 },
        },
        target = {
            barFx = { health = { speed = 0.9, strength = 0.1 }, power = { strength = 0.6 } }, crestCircle = false,
            crestPos = "topright", crestSpotOld = true, crestY = 10, dotSkull = false, dotTint = false,
            eliteDragon = false, eliteOutline = false,
            glowPortrait = { glowColor = "unit", glowPart = "soft", glowPx = 27 }, height = 40,
            hideFullHealth = true, lean = 0.2, levelCircle = false, levelPos = "bottomright", levelSpotOld = true,
            levelX = -4, levelY = -19, markerSize = 20, media = { healthBack = "daylight" }, nameColor = "white",
            nameOnBar = true, namePos = "center", ownAngle = true,
            parts = {
                order = {
                    "buffs", "name", "healthText", "pvp", "leader", "level", "combo", "threat", "crest", "text4",
                    "text3", "text2", "text1", "powerText", "marker", "debuffs", "power", "health", "castbar",
                    "portrait",
                },
            },
            portraitAt = "free", portraitLook = "bare", portraitRing = "dark", portraitRingLine = false,
            portraitRingWidth = "none", portraitScale = 1.5, portraitShade = false, portraitShadowFixed = true,
            powerHeight = 6, powerWidth = 250, reverseFill = true,
            shell = { borderPx = 7, cornerPx = 10, shadowPx = 3 }, showDead = false, showLeader = false,
            showMarker = false, showPvP = false, showThreat = false, slant = false,
            tab = { borderPx = 13, cornerPx = 10, own = true, x = 10, y = -10 }, tabHeight = 18, threatTag = false,
            width = 250,
        },
        targetAuras = {
            buffCountSize = 6, buffGrow = "left", buffRows = 1, buffSize = 26, buffSpacing = 2, buffSwipe = true,
            buffTimeSize = 10, buffTimers = false, buffY = 2, debuffGrow = "right", debuffShortTimers = true,
            debuffSize = 23, debuffSpacing = 2, debuffSwipe = true, debuffTimeSize = 16, debuffTimers = false,
            debuffY = 2, iconBorder = { buff = "accent", glow = false, glowPart = "off", px = 1 },
        },
        targetCastbar = {
            barFx = { speed = 0.25, style = "comet" }, height = 30, lean = 0.5, ownAngle = true,
            shell = { borderPx = 7, cornerPx = 10, shadowPx = 3 }, showIcon = false, slant = true,
            spell = { pos = "center" }, strata = "HIGH", time = { show = false }, width = 250,
        },
        targetText = { big = 22, name = 15 },
        targettarget = {
            barFx = { power = { style = "flow" } }, fade = { delay = 2 }, height = 20, lean = 0.5,
            nameColor = "white", nameLimitLen = 8, namePos = "top", nameY = -1, ownAngle = true,
            portraitShadowFixed = true, reverseFill = true, shell = { borderPx = 7, cornerPx = 10, shadowPx = 3 },
            showName = false, slant = false, width = 66,
        },
        targettargetText = { name = 12 },
    },
}

Profiles.PRESET_GENERAL["Daylight Special"] = {
    accent = "gradient", borderAlpha = 0.8, borderColor = "custom", borderCustom = { 0, 0, 0 }, borderPx = 4,
    cornerPx = 24, fadeEngine = 8,
    fadeGroups = {
        {
            fade = {
                alpha = 0, delay = 2, mode = "ooc", mouseover = true, opacity = 1, target = true,
                targetEnemy = false,
            },
            id = 1,
            members = {
                ["ActionBars:bars.bar2.fade"] = true, ["ActionBars:bars.main.fade"] = true,
                ["UnitFrames:player.portraitFade"] = true,
            },
            name = "bars",
        },
    },
    frameAnchors = { ["unitframes.party"] = "BOTTOM" },
    frameScales = {
        ["unitframes.party"] = 1.1024, ["unitframes.player"] = 1.1024, ["unitframes.raid"] = 1.1024,
        ["unitframes.raid40"] = 1.1024, ["unitframes.target"] = 1.1024, ["unitframes.targetCastbar"] = 1.1024,
        ["unitframes.targetPortrait"] = 1.1024, ["unitframes.targettarget"] = 1.1024,
    },
    glowAlpha = 0.75, glowColor = "accent", glowLit = false, glowPx = 9,
    gradients = {
        colors = {
            CAST_LOCKED = { hi = { 0.7216, 0.3961, 0.6941 }, lo = { 0.6392, 0.6392, 0.6157 } },
            SWING_MAIN = { hi = { 0.2118, 0.2078, 0.2039 }, lo = { 0.6784, 0.6745, 0.6471 } },
            THREAT_LOST = { hi = { 1, 0, 0.7725 }, lo = { 0.7059, 0.3373, 0.6157 } },
            THREAT_ON = { hi = { 1, 0.2941, 0.251 }, lo = { 1, 0.1529, 0.1294 } },
        },
    },
    heavyBorder = false,
    lastNames = {
        party = "first", player = "first", raid = "first", target = "initialLast", targettarget = "first",
    },
    sct = {
        kinds = { low = { on = false } }, numbers = "short",
        streams = { heals = { motion = "stack" }, hits = { motion = "stack" }, notes = { size = 33 } },
    },
    shadowAlpha = 0, shadowPx = 0,
}

Profiles.PRESET_WHOLE["Daylight Special"] = {
    screen = { 2133.3, 1200 },
    positions = {
        ["actionbars.bagBar"] = { 491.1, -451.7 }, ["actionbars.bar2"] = { 226.2, -559.9 },
        ["actionbars.left"] = { 691.5, -425 }, ["actionbars.main"] = { -226.2, -559.9 },
        ["actionbars.microMenu"] = { 491.1, -403.3 }, ["actionbars.right"] = { 691.5, -556 },
        ["actionbars.stance"] = { -398.1, -507.9 }, ["actionbars.totemtimers"] = { -143.9, -272.1 },
        chat = { -829.8, -436.2 },
        ["chat.side"] = { 931.2, -472.6 }, ["game.AlertFrame"] = { 270, -170 },
        ["game.ChatAlertFrame"] = { -858.9, -235 }, ["game.GroupLootContainer"] = { 627.1, 107.5 },
        ["game.LootFrame"] = { 431.7, -59.4 }, ["infopanel.meter.w5"] = { 933.4, -488.8 },
        ["infopanel.tracker"] = { [1] = 924.7, [2] = 192.7, carried = true, follows = true },
        ["infopanel.xp"] = { 0, -588.5 }, ["qol.bg"] = { 0, 455.8 }, ["qol.loot"] = { 910.4, -487.1 },
        ["qol.welcome"] = { 3.9, 342.7 }, ["qol.zone"] = { 0, 416 }, ["quests.progress"] = { 2.2, 125.6 },
        ["quests.tracker"] = { 942.4, 175.8 },
        tooltip = { [1] = 631, [2] = -255.9, at = "BOTTOMRIGHT", ax = 731.3, ay = -295.6 },
        ["unitframes.arena"] = { 707.8, 101.3 }, ["unitframes.focustarget"] = { 697.7, -137.2 },
        ["unitframes.leader"] = { -1061.6, -182.5 },
        ["unitframes.party"] = { [1] = -981, [2] = 193.7, at = "BOTTOM", ax = -981, ay = 90.7 },
        ["unitframes.player"] = { -187.6, -406.6 }, ["unitframes.playerCastbar"] = { 0, -226.2 },
        ["unitframes.playerPortrait"] = { 0, -558.8 }, ["unitframes.playerPower"] = { 0.6, -247.5 },
        ["unitframes.pull"] = { 0, 142.8 },
        ["unitframes.raid"] = { [1] = -907.1, [2] = 224.5, at = "TOPLEFT", ax = -995, ay = 333.2 },
        ["unitframes.raid40"] = { -862.3, 393.6 }, ["unitframes.swingMain"] = { 0, -226.2 },
        ["unitframes.swingOff"] = { -187.6, -324.2 }, ["unitframes.target"] = { 187.6, -406.6 },
        ["unitframes.targetCastbar"] = { 187.6, -463.1 }, ["unitframes.targetPortrait"] = { 0, -408.8 },
        ["unitframes.targettarget"] = { 0, -468.6 },
    },
    layout = "5 0 59 0 0 0 7 7 UIParent 0.0 26.0 -1 ##$$%/&%'%)$+$,$ 0 1 0 7 7 UIParent 0.0 59.5 -1 ##$$%/&%'%(#,$ "
        .. "0 2 0 6 7 UIParent -423.0 26.0 -1 ##$%%/&%'%(#,$ 0 3 0 6 7 UIParent 224.0 26.0 -1 ##$%%/&%'%(#,$ 0 4 "
        .. "1 5 5 UIParent -5.0 -77.0 -1 #$$$%/&('%(#,$ 0 5 1 1 4 UIParent 0.0 0.0 -1 ##$$%/&('%(#,$ 0 6 1 1 4 "
        .. "UIParent 0.0 -50.0 -1 ##$$%/&('%(#,$ 0 7 1 1 4 UIParent 0.0 -100.0 -1 ##$$%/&('%(#,$ 0 10 0 6 7 "
        .. "UIParent -200.0 97.0 -1 ##$$&$'% 0 11 0 8 7 UIParent 200.0 97.0 -1 ##$$&$'%,# 0 12 0 7 7 UIParent "
        .. "0.0 97.0 -1 ##$$&$'% 1 -1 1 4 4 UIParent 0.0 0.0 -1 ##$#%# 2 -1 1 2 2 UIParent 0.0 0.0 -1 ##$#%(&( 3 "
        .. "0 1 8 7 UIParent -300.0 250.0 -1 $#3# 3 1 1 6 7 UIParent 300.0 250.0 -1 %#3# 3 2 1 6 7 UIParent "
        .. "520.0 265.0 -1 %#&#3# 3 3 1 0 2 CompactRaidFrameManager 0.0 -7.0 -1 '#(#)#-=.+/#1$3#5#6(7-7$8(9( 3 4 "
        .. "1 0 2 CompactRaidFrameManager 0.0 -5.0 -1 ,#-=.+/#0#1#2(3#5#6(7-7$8(9( 3 5 1 5 5 UIParent 0.0 0.0 -1 "
        .. "&#*$3# 3 6 1 5 5 UIParent 0.0 0.0 -1 -=.+/#4$5#6(7-7$8(9( 3 7 1 4 4 UIParent 0.0 0.0 -1 3# 4 -1 1 7 "
        .. "7 UIParent 0.0 -4.0 -1 # 5 -1 0 7 7 UIParent 323.5 115.0 -1 # 6 0 1 2 2 UIParent -255.0 -10.0 -1 "
        .. "##$#%#&.(()( 6 1 1 2 2 UIParent -270.0 -155.0 -1 ##$#%#'+(()(-$ 6 2 1 1 1 UIParent 0.0 -25.0 -1 "
        .. "##$#%$&.(()(+#,-,$ 7 -1 1 7 7 UIParent 0.0 -4.0 -1 # 8 -1 0 6 6 UIParent 75.0 145.0 -1 #'$G%%&C 9 -1 "
        .. "0 7 7 UIParent -464.0 153.7 -1 # 10 -1 0 4 4 UIParent 431.7 -59.4 -1 # 11 -1 0 7 7 UIParent 587.0 "
        .. "422.0 -1 # 12 -1 0 2 2 UIParent -24.0 -327.3 -1 #K$#%# 13 -1 1 7 7 UIParent 116.5 6.0 -1 ##$#%) 14 "
        .. "-1 1 6 8 MicroMenuContainer 7.0 -4.0 -1 ##$#%( 15 0 0 1 1 UIParent 158.0 -242.0 -1 &- 15 1 1 7 7 "
        .. "UIParent 0.0 17.0 -1 &- 16 -1 1 5 5 UIParent 0.0 0.0 -1 #( 17 -1 1 1 1 UIParent 0.0 -100.0 -1 ## 18 "
        .. "-1 1 5 5 UIParent 0.0 0.0 -1 #- 19 -1 1 7 7 UIParent 0.0 0.0 -1 ## 20 0 0 7 7 UIParent 0.0 182.0 -1 "
        .. "##$/%$&('%(-($)#+$,$-$ 20 1 1 7 7 UIParent 0.0 240.0 -1 ##$*%$&('%(-($)#+$,$-$ 20 2 0 4 4 UIParent "
        .. "0.0 -300.0 -1 ##$$%$&('((-($)#+$,$-$ 20 3 1 7 7 UIParent 420.0 430.0 -1 #$$$%#&('((-($)#*#+$,$-$.-.$ "
        .. "21 -1 1 7 7 UIParent -410.0 380.0 -1 ##%#&#'((()#*-*$+#,&-#.#/(0#1# 22 0 1 8 7 UIParent -457.0 336.0 "
        .. "-1 #$$$%#&('((#)U*$+%,$-#.#/U0% 22 1 1 1 1 UIParent 0.0 -40.0 -1 &('()U*#+% 22 2 1 1 1 UIParent 0.0 "
        .. "-90.0 -1 &('()U*#+% 22 3 1 1 1 UIParent 0.0 -130.0 -1 &('()U*#+% 23 -1 0 7 7 UIParent 540.0 542.0 -1 "
        .. "##$#%$&7&%'7(%)U+$,$-$.(/U 24 -1 1 1 1 UIParent 0.0 -182.0 -1 # 25 -1 0 6 7 UIParent -200.0 97.0 -1 "
        .. "# 26 0 1 5 3 MainActionBar 30.0 5.0 -1 ## 26 1 1 3 5 BagsBar -30.0 5.0 -1 ## 27 -1 1 4 4 Minimap "
        .. "-68.0 -68.0 -1 #- 28 -1 1 4 4 UIParent 0.0 0.0 -1 #( 29 0 1 7 7 UIParent 0.0 450.0 -1 "
        .. "#($U%#&D&%'2($)$ 29 1 1 7 7 UIParent 0.0 425.0 -1 #($U%#&D&%'2($)$ 29 2 1 7 7 UIParent 0.0 400.0 -1 "
        .. "#($U%#&D&%'2($)$"
}
