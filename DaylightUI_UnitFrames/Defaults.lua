-- Default settings for the unit frames module. Sizes are in UI units;
-- borders are drawn by the core in physical pixels on top of these.

local _, ns = ...

-- copies a text color (Style.INK), since a saved color is written into its own table
local INK = DaylightUI.Style.INK
local function ink(c) return { c[1], c[2], c[3] } end

-- Where pieces sit (spots, grow, nudge) comes from the core, shared with the nameplates.
ns.Spots = DaylightUI.Spots

-- Add piece (Design mode): every frame has a few empty slots for extra pieces,
-- all off. Adding one turns a free slot on, removing it resets the slot to
-- these values. Fixed slots mean every option row has a default.
ns.TEXT_SLOTS = { "t1", "t2", "t3", "t4" }
ns.AURA_SLOTS = { "x1", "x2", "x3", "x4" }
-- kind (and kind2, kind3, where "none" means nothing more): level | health |
-- power | name | class | status | group | guild | classification, joined by sep (Texts.lua).
local function textSlots()
    local out = {}
    for _, k in ipairs(ns.TEXT_SLOTS) do
        out[k] = { show = false, kind = "level", kind2 = "none", kind3 = "none", sep = "space", spot = "left",
                   x = 0, y = 0, size = 11,
                   healthFormat = "value", powerFormat = "value" }
    end
    return out
end
-- what: debuffs | buffs, each with its own filter (AuraGroups.lua).
local function auraSlots(into)
    for _, k in ipairs(ns.AURA_SLOTS) do
        into[k] = { show = false, what = "debuffs", debuffWhich = "dispel", buffWhich = "heals", spot = "topleft",
                    grow = "right", size = 14, max = 3, rows = 1, perRow = 0, spacing = 2, x = 0, y = 0, timers = false,
                    shortTimers = false, swipe = false, tooltips = false, timeSize = 8, countSize = 10, counts = true }
    end
    return into
end

-- A big defensive on a member (AuraGroups.lua): on for retail, there but off on
-- Forever. The icon sits over the frame's top right corner, and a dispel icon there
-- draws on top of it. edge: the frame's edge lights up in edgeColor.
local function defensives()
    return { show = DaylightUI.ForGame(false, true), spot = "topright", grow = "left", size = 16, max = 1, rows = 1, perRow = 0,
             spacing = 2, x = 7, y = 9, timers = true, shortTimers = false, swipe = false, tooltips = false, timeSize = 9,
             countSize = 10, counts = true, edge = true, edgeColor = { 0.941, 0.804, 0.400 } }
end

-- Heal indicators (Indicators.lua). Off by default (the Healer setup turns them
-- on). Three squares along the top and one under them for a priest's Weakened
-- Soul, using your class's picks. Two more, off, in the bottom corners for a
-- group buff or two.
local function indicators(size)
    local function sq(spot, show)
        return { show = show, spell = "auto", spot = spot, x = 0, y = 0, paint = "spell", custom = { 1, 1, 1 } }
    end
    return { show = false, size = size, swipe = true, look = "square", i1 = sq("topleft", true), i2 = sq("top", true),
             i3 = sq("topright", true), i4 = sq("bottom", true), i5 = sq("bottomleft", false),
             i6 = sq("bottomright", false) }
end

ns.DEFAULTS = {
    player = { enabled = true, texts = textSlots(), namePos = "bar", nameX = 0, nameY = 0, nameColor = "global", nameCustom = { 1, 1, 1 }, percentColor = "white", percentCustom = { 1, 1, 1 }, nameLimitLen = 0, tabHeight = 16, portraitScale = 1, portraitAt = "frame", portraitIconsStay = false, portraitOwnFade = false, portraitFade = DaylightUI.Fade.Defaults(), width = 187, height = 43, showPower = true, powerHeight = 11, powerAt = "inside", powerOwnFade = false, powerFade = DaylightUI.Fade.Defaults({ empty = false, full = false }), powerWidth = 187, powerSlant = true, powerSlantBoth = false, powerSlantUnder = false, powerSlantUnderLeft = false, powerOwnAngle = false, powerLean = 0.21, showName = true, nameOnBar = false, showPercent = true,
               slant = true, bigNumber = true, healthText = "value", percentSign = false, hideFullHealth = false, reverseFill = false, portrait = "class", portraitRing = "class", portraitShape = "round", portraitLook = "socket", portraitShade = true, portraitGlow = false, portraitDrop = true, portraitRingWidth = "normal", portraitRingLine = true, portraitBox = "square", portraitX = 0, portraitY = 0, portraitShadowFixed = false, portraitDragon = false, portraitDragonColor = "class",
               predictHeals = true, predictAbsorbs = true, showThreat = true, threatGlow = false, threatRingGlow = false,
               showLevel = false, levelCircle = true, levelPos = "ring", levelX = 0, levelY = 0, levelTextSize = 0, levelColor = "difficulty", levelCustom = { 1, 1, 1 }, showLeader = true, showResting = true, showCombat = false, showPvP = true, pvpSize = 1, leaderSize = 1, restSize = 1, restPos = "home", restX = 0, restY = 0, showPowerText = false, powerFormat = "value", powerPercentSign = false, hideFullPower = false, powerTextPos = "inner", healthTextPos = "inner", healthTextX = 0, healthTextY = 0, powerTextX = 0, powerTextY = 0, druidMana = true,
               costPreview = true, costColor = { 0, 0, 0 }, costAlpha = 0.45, regenSweep = "off", regenTicks = false, fade = DaylightUI.Fade.Defaults({ fullHealth = false, fullMana = false, target = true }) },
    target = { enabled = true, texts = textSlots(), namePos = "bar", nameX = 0, nameY = 0, nameColor = "global", nameCustom = { 1, 1, 1 }, percentColor = "white", percentCustom = { 1, 1, 1 }, nameLimitLen = 0, tabHeight = 16, portraitScale = 1, portraitAt = "frame", portraitIconsStay = false, portraitOwnFade = false, portraitFade = DaylightUI.Fade.Defaults(), markerSize = 16, width = 187, height = 43, showPower = true, powerHeight = 11, powerAt = "inside", powerOwnFade = false, powerFade = DaylightUI.Fade.Defaults({ empty = false, full = false }), powerWidth = 187, powerSlant = true, powerSlantBoth = false, powerSlantUnder = false, powerSlantUnderLeft = false, powerOwnAngle = false, powerLean = 0.21, showName = true, nameOnBar = false, showPercent = true,
               showMarker = true, showClassification = true, crestCircle = true, eliteOutline = true, eliteDragon = true, crestPos = "home", crestX = 0, crestY = 0, slant = true, bigNumber = true, healthText = "percent", percentSign = false, hideFullHealth = false, showDead = true, reverseFill = false,
               portrait = "class", portraitRing = "class", portraitShape = "round", portraitLook = "socket", portraitShade = true, portraitGlow = false, portraitDrop = true, portraitRingWidth = "normal", portraitRingLine = true, portraitBox = "square", portraitX = 0, portraitY = 0, portraitShadowFixed = false, predictHeals = true, predictAbsorbs = true, showThreat = true, threatTag = true,
               -- The threat % tag (UF.LayoutThreatTag), on the frame or on its own
               -- mover. 0 height means the name tab's, 0 size fits the tag.
               threatTagAt = "frame", threatTagX = 0, threatTagY = 0, threatTagWidth = 36, threatTagHeight = 0,
               threatTagSize = 0, threatTagColor = "threat", threatTagBox = true, threatTagSlant = true,
               dotTint = true, dotSkull = true,
               showLevel = true, levelCircle = true, levelPos = "ring", levelX = 0, levelY = 0, levelTextSize = 0, levelColor = "difficulty", levelCustom = { 1, 1, 1 }, showLeader = true, showPvP = true, pvpSize = 1, leaderSize = 1, showPowerText = false, powerFormat = "value", powerPercentSign = false, hideFullPower = false, powerTextPos = "inner", healthTextPos = "inner", healthTextX = 0, healthTextY = 0, powerTextX = 0, powerTextY = 0, fade = DaylightUI.Fade.Defaults() },
    targettarget = { enabled = true, showPercent = false, namePos = "bar", nameX = 0, nameY = 0, healthText = "percent", healthTextPos = "inner", healthTextX = 0, healthTextY = 0, percentSign = false, hideFullHealth = false, nameColor = "global", nameCustom = { 1, 1, 1 }, percentColor = "white", percentCustom = { 1, 1, 1 }, nameLimitLen = 0, width = 94, height = 22, showName = true, slant = true, reverseFill = false,
                     -- Power bar off by default, since most people only glance to see who it is.
                     showPower = false, powerHeight = 4, powerTextPos = "inner", powerTextX = 0, powerTextY = 0,
                     showPowerText = false, powerFormat = "value", powerPercentSign = false, hideFullPower = false,
                     -- A portrait is off by default on the small frames, and so are its icons.
                     portrait = "none", portraitRing = "class", portraitShape = "round", portraitLook = "socket", portraitShade = true, portraitGlow = false, portraitDrop = true, portraitRingWidth = "normal", portraitRingLine = true, portraitBox = "square", portraitX = 0, portraitY = 0, portraitShadowFixed = false, portraitScale = 1,
                     showLevel = false, levelCircle = true, levelPos = "ring", levelX = 0, levelY = 0, levelTextSize = 0, levelColor = "difficulty", levelCustom = { 1, 1, 1 }, showLeader = false, leaderSize = 1, showPvP = false, pvpSize = 1,
                     predictHeals = true, predictAbsorbs = true, fade = DaylightUI.Fade.Defaults() },
    pet = { enabled = true, showPercent = false, namePos = "bar", nameX = 0, nameY = 0, healthText = "percent", healthTextPos = "inner", healthTextX = 0, healthTextY = 0, percentSign = false, hideFullHealth = false, powerTextPos = "inner", powerTextX = 0, powerTextY = 0, nameColor = "global", nameCustom = { 1, 1, 1 }, percentColor = "white", percentCustom = { 1, 1, 1 }, nameLimitLen = 0, width = 94, height = 20, powerHeight = 4, showPower = true, showName = true, slant = true,
            reverseFill = false, showPowerText = false, powerFormat = "value", powerPercentSign = false, hideFullPower = false,
            portrait = "none", portraitRing = "class", portraitShape = "round", portraitLook = "socket", portraitShade = true, portraitGlow = false, portraitDrop = true, portraitRingWidth = "normal", portraitRingLine = true, portraitBox = "square", portraitX = 0, portraitY = 0, portraitShadowFixed = false, portraitScale = 1,
            showLevel = false, levelCircle = true, levelPos = "ring", levelX = 0, levelY = 0, levelTextSize = 0, levelColor = "difficulty", levelCustom = { 1, 1, 1 }, showLeader = false, leaderSize = 1, showPvP = false, pvpSize = 1,
            predictHeals = true, predictAbsorbs = true, fade = DaylightUI.Fade.Defaults({ fullHealth = false }), happiness = true, happinessBar = false,
            happinessLook = "square", happinessSide = "right", happinessSpot = "outleft", happinessSize = 16, happinessX = 0, happinessY = 0,
            -- The name on the bar, or with nameOnBar off, in a small tab above the frame like the others.
            nameOnBar = true, tabHeight = 14 },
    focus = { enabled = true, texts = textSlots(), namePos = "bar", nameX = 0, nameY = 0, nameColor = "global", nameCustom = { 1, 1, 1 }, percentColor = "white", percentCustom = { 1, 1, 1 }, nameLimitLen = 0, tabHeight = 16, portraitScale = 1, portraitAt = "frame", portraitIconsStay = false, portraitOwnFade = false, portraitFade = DaylightUI.Fade.Defaults(), markerSize = 13, powerTextPos = "inner", powerTextX = 0, powerTextY = 0, width = 153, height = 34, showPower = true, powerHeight = 7, powerAt = "inside", powerOwnFade = false, powerFade = DaylightUI.Fade.Defaults({ empty = false, full = false }), powerWidth = 153, powerSlant = true, powerSlantBoth = false, powerSlantUnder = false, powerSlantUnderLeft = false, powerOwnAngle = false, powerLean = 0.21, showName = true, nameOnBar = false, showPercent = true,
              showMarker = true, slant = true, portrait = "class", portraitRing = "class", portraitShape = "round", portraitLook = "socket", portraitShade = true, portraitGlow = false, portraitDrop = true, portraitRingWidth = "normal", portraitRingLine = true, portraitBox = "square", portraitX = 0, portraitY = 0, portraitShadowFixed = false, predictHeals = true, predictAbsorbs = true,
              showThreat = true, showLevel = true, levelCircle = true, levelPos = "ring", levelX = 0, levelY = 0, levelTextSize = 0, levelColor = "difficulty", levelCustom = { 1, 1, 1 }, showLeader = true, showPvP = true, pvpSize = 1, leaderSize = 1, showPowerText = false, powerFormat = "value", powerPercentSign = false, hideFullPower = false, fade = DaylightUI.Fade.Defaults(),
              healthText = "percent", healthTextPos = "inner", healthTextX = 0, healthTextY = 0, percentSign = false, hideFullHealth = false, reverseFill = false },
    -- at: where it sits (CastBar.AT). "below" hangs under your frame, "above"
    -- sits over it, "free" uses its own mover. x/y nudge it above or below.
    playerCastbar = { enabled = true, at = "below", x = 0, y = 0, width = 285, height = 27, showIcon = false, slant = true, slantLeft = false, slantUnder = false, slantUnderLeft = false, ownAngle = false, lean = 0.21, reverseFill = false,
                      from = "frame",   -- when hung "below": under the player frame, or "power" for under a free-standing power bar (player.powerAt free)
                      shell = { own = false, borderPx = 8, cornerPx = 6, shadowPx = 4 },   -- its own border (UF.OwnShell)
                      fade = DaylightUI.Fade.Defaults() },
    -- The target's cast bar: inside its frame over the power bar (at = "power"),
    -- or its own bar with its own size above or below the frame (nudged by
    -- x/y) or on its own mover ("free").
    -- insideText*: its text while inside the frame (size 0 fits the power bar,
    -- X/Y nudge both texts).
    targetCastbar = { enabled = true, at = "power", x = 0, y = 0, fitFrame = true, width = 240, height = 22, showIcon = true, slant = false, slantLeft = false, slantUnder = false, slantUnderLeft = false, ownAngle = false, lean = 0.21, reverseFill = false,
                      insideTextSize = 0, insideTextX = 0, insideTextY = 0,
                      shell = { own = false, borderPx = 8, cornerPx = 6, shadowPx = 4 } },   -- its own border, as a bar of its own
    -- Every cast bar's colors, fill and interrupts.
    casts = { cast = { 0.78, 0.62, 0.30 }, channel = { 0.78, 0.62, 0.30 }, locked = { 0.42, 0.42, 0.45 },
              interrupted = { 0.52, 0.17, 0.15 }, flash = true,
              -- fill: "plain" (the colors above), "daylight" (the Daylight
              -- gradient), "pair" (the Gradients page's Cast / Channel pairs)
              -- or "customGradient" (the colors in customGradient).
              classColor = false, fill = "pair", customGradient = DaylightUI.Style.DefaultStops(),
              -- Target and focus: an interrupt animation (Motion.KICKS) and
              -- "Kicked by <name>" to the right of the bar or "below" it.
              -- kickMark: a thin line on an enemy's cast where your
              -- interrupt comes off cooldown (DUI.Interrupt).
              kickStyle = "blade", kickedBy = true, kickedByPos = "right", kickMark = false, kickColor = false,
              -- channelTicks: lines on your own bar where each tick of a channel lands.
              channelTicks = false,
              -- instant: your bar also shows spells with no cast time, over
              -- the global cooldown: "drain" from full, or "fill" up like a cast.
              instant = false, instantFill = "drain",
              -- latency: the end of your own bar tinted by your delay to the
              -- server, in latencyColor (its alpha too): the interrupted red.
              latency = false, latencyColor = { 0.52, 0.17, 0.15, 0.5 },
              -- spellColors: your own spells in a color of their own, a list
              -- of { name, icon, color }, matched by name (every rank).
              spellColors = {} },
    -- The focus cast bar: inside its frame over the power bar, or its own.
    focusCastbar = { enabled = true, at = "power", x = 0, y = 0, fitFrame = true, width = 200, height = 20, showIcon = true, slant = false, slantLeft = false, slantUnder = false, slantUnderLeft = false, ownAngle = false, lean = 0.21, reverseFill = false,
                     shell = { own = false, borderPx = 8, cornerPx = 6, shadowPx = 4 } },
    -- Each party member's cast bar (PartyCasts.lua): inside the frame over the
    -- power bar ("power"), hung under it and sliding out ("slide"), or its own
    -- bar beside the frame ("free", with spot right|left|below|above and x/y).
    -- insideTextSize: its text inside the frame (0 fits the power bar).
    partyCastbar = { enabled = true, at = "power", spot = "right", x = 0, y = 0, width = 140, height = 10, showIcon = true,
                     slant = false, slantLeft = false, slantUnder = false, slantUnderLeft = false,
                     insideTextSize = 0, reverseFill = false,
                     shell = { own = false, borderPx = 8, cornerPx = 6, shadowPx = 4 } },
    -- The target's and focus's own cast bar colors.
    targetCasts = { cast = { 0.78, 0.62, 0.30 }, channel = { 0.78, 0.62, 0.30 }, locked = { 0.42, 0.42, 0.45 },
                    interrupted = { 0.52, 0.17, 0.15 }, classColor = false, customGradient = DaylightUI.Style.DefaultStops() },
    -- The healers' mana list (HealerMana.lua), with its own mover. low: the percent
    -- where a bar turns red. showIn: "party", "raid" or "both".
    healerMana = { enabled = DaylightUI.ForGame(false, true), showIn = "both", width = 190, height = 18, spacing = 6, growUp = false,
                   textSize = 13, low = 30, onlyCombat = false,
                   shell = { own = false, borderPx = 8, cornerPx = 6, shadowPx = 4 } },
    -- Swing timers: under the player cast bar (attach) or on their own mover.
    -- inCast: one bar for swings and casts, in the cast bar's spot and size.
    swing = { enabled = true, attach = true, inCast = false, mainHand = true, width = 204, height = 14, visibility = "swinging",
              shell = { own = false, borderPx = 8, cornerPx = 6, shadowPx = 4 },   -- its own border (UF.OwnShell)
              offHand = true, ranged = true, stopCue = false, rangeText = false, showText = true, queue = true, classColor = false, fill = "pair",
              customGradient = DaylightUI.Style.DefaultStops(),   -- fill "customGradient": every hand's bar in these colors
              slant = false, slantLeft = false, slantUnder = false, slantUnderLeft = false, ownAngle = false, lean = 0.21, showIcon = false, textSize = 12, reverseFill = false, spacing = 0, growUp = false,
              colors = { main = { 0.80, 0.68, 0.46 }, off = { 0.62, 0.56, 0.46 }, ranged = { 0.50, 0.66, 0.52 },
                         queued = { 0.86, 0.44, 0.32 }, cleave = { 0.42, 0.78, 0.50 } },
              cleaveOwn = true,   -- Cleave in its own color, else the queued one (profiles from before it: Upgrade.lua)
              fade = DaylightUI.Fade.Defaults() },
    -- Druid form bars (DruidBars.lua): the rage and energy each form will start
    -- with, and mana in a form. Their own page, settings and unlock handle.
    druid = { enabled = false, layout = "under", attach = true, width = 0, height = 12, spacing = 2, growUp = false, reverseFill = false,
              shell = { own = false, borderPx = 1, cornerPx = 2, shadowPx = 2 },
              slant = true, slantLeft = false, slantUnder = false, slantUnderLeft = false, ownAngle = false, lean = 0.21,
              fill = "pair", colors = { mana = { 0.22, 0.42, 0.86 }, rage = { 0.86, 0.24, 0.18 }, energy = { 0.92, 0.80, 0.30 } },
              faintAlpha = 0.3, showText = true, textFormat = "value", showLabel = true, textSize = 10, iconSize = 16,
              showMana = true, showRage = true, showEnergy = true, showFormBar = false, furor = "auto" },
    combo = { enabled = true, size = 14, fullRed = true,
        height = 0, gap = 3, x = 0, y = 0,
        color = { 1.0, 0.82, 0.25 }, fullColor = { 0.95, 0.22, 0.2 },
        colorMode = "color", customGradient = DaylightUI.Style.DefaultStops(), fullAll = false, empty = 0.4, border = 2, slant = true, anchor = "target",
        slantOuter = false, slantUnder = false, slantUnderOuter = false,
        side = "below", align = "inner", stretch = false },
    party = { enabled = true, texts = textSlots(), nameColor = "global", nameCustom = { 1, 1, 1 }, percentColor = "white", percentCustom = { 1, 1, 1 }, nameLimitLen = 0, tabHeight = 16, portraitScale = 1, markerSize = 13, powerTextPos = "inner", width = 170, height = 34, showPower = true, powerHeight = 7, spacing = 38, showName = true, nameOnBar = false,
              showPercent = true, slant = true, bigNumber = true, healthText = "percent", percentSign = false, hideFullHealth = false, reverseFill = false, portrait = "class", portraitRing = "class", portraitShape = "round", portraitLook = "socket", portraitShade = true, portraitGlow = false, portraitDrop = true, portraitRingWidth = "normal", portraitRingLine = true, portraitBox = "square", portraitX = 0, portraitY = 0, portraitShadowFixed = false,
              showMarker = true, predictHeals = true, predictAbsorbs = true, showThreat = true,
              showLevel = true, levelCircle = true, levelPos = "ring", levelX = 0, levelY = 0, levelTextSize = 0, levelColor = "difficulty", levelCustom = { 1, 1, 1 }, showLeader = true, showPvP = true, pvpSize = 1, leaderSize = 1, leaderPx = 11, showPowerText = false, powerFormat = "value", powerPercentSign = false, hideFullPower = false, healthTextPos = "inner", healthTextX = 0, healthTextY = 0, powerTextX = 0, powerTextY = 0,
              fade = DaylightUI.Fade.Defaults(), showRole = true,
              -- Aura groups (AuraGroups.lua), matching the old party rows: debuffs
              -- under the frame from its right end, your buffs from its left.
              indicators = indicators(10),
              auras = auraSlots({
                  -- Debuff tooltips on: what's on a party member matters
                  -- more than a mouseover cast while the cursor is over an icon.
                  debuffs = { show = true, which = "all", spot = "below", grow = "left", size = 18, max = 4,
                              rows = 1, perRow = 0, spacing = 2, x = 0, y = 0, timers = true, shortTimers = false, swipe = false, tooltips = true, timeSize = 8, countSize = 10, counts = true },
                  cc = { show = false, spot = "center", grow = "center", size = 18, max = 1, rows = 1, perRow = 0, spacing = 2,
                         x = 0, y = 0, timers = true, shortTimers = false, swipe = false, tooltips = true, timeSize = 9, countSize = 10, counts = true },
                  buffs = { show = true, which = "heals", spot = "below", grow = "right", size = 14, max = 4,
                            rows = 1, perRow = 0, spacing = 2, x = 0, y = 0, timers = true, shortTimers = false, swipe = false, tooltips = false, timeSize = 8, countSize = 10, counts = true },
                  defensives = defensives(),
              }),
              -- Header layout: down or across, frames per line, sorting, you.
              direction = "columns", perLine = 5, groupSpacing = 4, sortBy = "role", hideSelf = true, showSolo = false,
              -- Grow from the bottom and/or the right (Group.Corner), or from
              -- the middle of the line so a short group sits centered (Group.Anchor).
              growUp = false, growLeft = false, growCenter = false,
              -- Tile look pieces, off or unused in the default look.
              fillVertical = false, showPower = true, namePos = "bar", nameAlign = "center", nameX = 0, nameY = 0, nameTag = true,
              rolePos = "home", roleSize = 11, roleX = 0, roleY = 0, markerPos = "home", markerX = 0, markerY = 0, leaderPos = "home", leaderX = 0, leaderY = 0, showReady = true, readyPos = "right", readySize = 14, readyX = 0, readyY = 0,
              showSummon = true, summonPos = "center", summonSize = 18, summonX = 0, summonY = 0,
              showLost = DaylightUI.ForGame(false, true), lostColor = { 0.361, 0.137, 0.149 }, lostStrength = 1, lostLine = true,
              showPhase = DaylightUI.ForGame(false, true), phasePos = "topright", phaseSize = 14, phaseX = 7, phaseY = 7, phaseFade = true, phaseAlpha = 0.5,
              showRez = true, rezPos = "left", rezSize = 18, rezX = 0, rezY = 0,
              roleHideDamage = false, roleHideInCombat = false, leaderHideInCombat = false,
              showDispel = false, dispelSize = 14, dispelHighlight = "none", dispelGlow = true, dispelAlpha = 0.3,
              dispelOnlyMine = true, dispelPos = "topright", dispelX = 0, dispelY = 0,
              -- Your target's tile gets an outline (GroupParts.lua).
              targetMark = true, targetMarkColor = "accent", targetMarkCustom = { 1, 1, 1 },
              -- Private boss debuffs addon code can't read (GroupPrivate.lua), big icons in the middle.
              privateAuras = true },
    partyText = { name = 11, percent = 10, big = 17, power = 0 },
    -- Party pets (PartyPets.lua): a small bar beside each member's frame while
    -- their pet is out, in the owner's class colors (color = owner|own).
    partyPet = { enabled = false, spot = "right", x = 0, y = 0, width = 80, height = 18, fillVertical = false, showPower = true, powerHeight = 3,
                 slant = true, reverseFill = false, color = "owner", showName = true, nameColor = "global", nameCustom = { 1, 1, 1 },
                 nameLimitLen = 0, showPercent = false, healthText = "percent", percentSign = false, hideFullHealth = false, healthTextPos = "inner",
                 percentColor = "white", percentCustom = { 1, 1, 1 }, showPowerText = false, powerFormat = "value", powerPercentSign = false,
                 hideFullPower = false, powerTextPos = "inner", predictHeals = true, predictAbsorbs = true },
    partyPetText = { name = 10, percent = 10, power = 0 },
    raid = { enabled = true, texts = textSlots(), showInParty = false, width = 72, height = 28, spacing = 2, groupSpacing = 4, showName = true,
             nameColor = "global", nameCustom = { 1, 1, 1 }, nameLimitLen = 0,
             direction = "columns", sortBy = "group", groups = 8, growUp = false, growLeft = false, growCenter = false,
             perLine = 5, fillVertical = false, hideSelf = false, namePos = "bar", nameAlign = "center", nameX = 0, nameY = 0, nameTag = true,
             -- Aura groups (AuraGroups.lua), placed by Spots on the tile.
             indicators = indicators(8),
             auras = auraSlots({
                 -- Calm by default: two small debuffs in the corner, crowd control
                 -- in the middle only while it lasts, no timer numbers.
                 debuffs = { show = true, which = "all", spot = "bottomright", grow = "left", size = 12, max = 2,
                             rows = 1, perRow = 0, spacing = 2, x = 0, y = 0, timers = false, shortTimers = false, swipe = false, tooltips = false, timeSize = 8, countSize = 10, counts = true },
                 cc = { show = true, spot = "center", grow = "center", size = 16, max = 1, rows = 1, perRow = 0, spacing = 2,
                        x = 0, y = 0, timers = false, shortTimers = false, swipe = false, tooltips = false, timeSize = 9, countSize = 10, counts = true },
                 -- bottomleft matches the old tile buffs' "below". An upgrade step leaves an unsaved spot at this.
                 buffs = { show = false, which = "heals", spot = "bottomleft", grow = "right", size = 14, max = 4,
                           rows = 1, perRow = 0, spacing = 2, x = 0, y = 0, timers = false, shortTimers = false, swipe = false, tooltips = false, timeSize = 8, countSize = 10, counts = true },
                 defensives = defensives(),
             }),
             showPercent = false, slant = false, showPower = true, powerHeight = 3, showMarker = true,
             predictHeals = true, predictAbsorbs = true, showThreat = true, showDispel = true, dispelSize = 12, dispelHighlight = "none", dispelGlow = true, dispelAlpha = 0.3, dispelOnlyMine = true, dispelPos = "topright", dispelX = 0, dispelY = 0, rolePos = "bottomleft", roleSize = 11, roleX = 0, roleY = 0, markerPos = "bottomright", markerSize = 11, markerX = 0, markerY = 0, leaderPos = "topleft", leaderPx = 11, leaderX = 0, leaderY = 0, showReady = true, readyPos = "right", readySize = 14, readyX = 0, readyY = 0,
              showSummon = true, summonPos = "center", summonSize = 18, summonX = 0, summonY = 0,
              showLost = DaylightUI.ForGame(false, true), lostColor = { 0.361, 0.137, 0.149 }, lostStrength = 1, lostLine = true,
              showPhase = DaylightUI.ForGame(false, true), phasePos = "topright", phaseSize = 14, phaseX = 7, phaseY = 7, phaseFade = true, phaseAlpha = 0.5,
              showRez = true, rezPos = "left", rezSize = 18, rezX = 0, rezY = 0, roleHideDamage = false, roleHideInCombat = false, leaderHideInCombat = false,
             showLeader = true, fade = DaylightUI.Fade.Defaults(), healthText = "percent", healthTextPos = "inner", healthTextX = 0, healthTextY = 0, percentSign = false, hideFullHealth = false, showRole = true,
             targetMark = true, targetMarkColor = "accent", targetMarkCustom = { 1, 1, 1 },
             privateAuras = true,
             -- Pets as tiles of their own beside the raid (RaidPets.lua): at right|left|free,
             -- the raid tile's size plus the extras.
             pets = { show = false, at = "right", perLine = 5, extraWidth = 0, extraHeight = 0 } },
    raidText = { name = 10, percent = 10 },
    portraits = { icons = "daylightspec", classIcons = {}, specIcons = {}, npc = true, npcLook = "daylight" },   -- classIcons: a pick per class token; specIcons: a pick per spec id; npc/npcLook: whether NPCs show icons on frames set to Icon, and which set (UF.NpcLook)
    range = { enabled = true, alpha = 0.45, groupOwn = false, alphaGroup = 0.45, spell = "none" },
    -- The leader drawer beside the group frames (Leader.lua).
    leader = { enabled = true, show = "tank", opens = "auto", slim = false },
    -- The pull timer's big number (Pull.lua).
    pull = { enabled = true },
    -- Your bars at your feet, like Legion's personal resource display
    -- (Personal.lua). Shown in combat or with a target, hidden otherwise.
    personal = { enabled = false, follow = "feet", x = 0, y = -35, width = 150, height = 10,
                 powerHeight = 5, showHealth = true, showPower = true, druidMana = true, combo = true, slant = true, slantLeft = false, castbar = false, swing = false,
                 comboStretch = true, comboSize = 14, comboHeight = 0, comboX = 0, comboY = 0,
                 predictHeals = true, predictAbsorbs = true,
                 -- Its own rows, shaped like playerAuras: off, over the bars, buffs from the left, debuffs from the right.
                 auras = { debuffs = false, buffs = false, debuffSpot = "above", debuffGrow = "left", debuffX = 0, debuffY = 0,
                           buffSpot = "above", buffGrow = "right", buffX = 0, buffY = 0, debuffSize = 26, maxDebuffs = 8,
                           buffSize = 20, maxBuffs = 8, debuffSpacing = 3, buffSpacing = 3, debuffRows = 2, buffRows = 2, debuffPerRow = 0, buffPerRow = 0,
                           debuffTimeSize = 12, buffTimeSize = 9, debuffCountSize = 10, buffCountSize = 10,
                           debuffFilter = "all", debuffTimers = true, buffTimers = true, debuffShortTimers = false, buffShortTimers = false,
                           debuffSwipe = false, buffSwipe = false, debuffTips = true, buffTips = true, buffFilter = "all" },
                 fade = DaylightUI.Fade.Defaults({ mode = "ooc", target = true, delay = 2 }) },
    -- Spot, grow and nudge (Spots.lua) for each row. Both over the frame,
    -- side by side: buffs from the left end, debuffs from the right, as on
    -- every frame.
    targetAuras = { debuffSpot = "above", debuffGrow = "left", debuffX = 0, debuffY = 0,
                    buffSpot = "above", buffGrow = "right", buffX = 0, buffY = 0, debuffSize = 26, debuffs = true, debuffFilter = "all",
                    maxDebuffs = 8, maxOtherDebuffs = 4, buffSize = 16, buffs = true, maxBuffs = 6,
                    debuffSpacing = 3, buffSpacing = 3, debuffRows = 4, buffRows = 3, debuffPerRow = 0, buffPerRow = 0,
                    debuffTimeSize = 12, buffTimeSize = 9, debuffCountSize = 10, buffCountSize = 10,
                    debuffTimers = true, buffTimers = true, debuffShortTimers = false, buffShortTimers = false,
                    debuffSwipe = false, buffSwipe = false, debuffTips = true, buffTips = true, buffFilter = "all" },
    -- The focus's own rows, shaped like the target's but smaller: off by
    -- default, and only your own debuffs once on, so it tracks what you put there.
    focusAuras = { debuffs = false, buffs = false, debuffSpot = "above", debuffGrow = "left", debuffX = 0, debuffY = 0,
                   buffSpot = "above", buffGrow = "right", buffX = 0, buffY = 0, debuffSize = 22, debuffFilter = "mine",
                   maxDebuffs = 6, maxOtherDebuffs = 3, buffSize = 16, maxBuffs = 6,
                   debuffSpacing = 3, buffSpacing = 3, debuffRows = 2, buffRows = 1, debuffPerRow = 0, buffPerRow = 0,
                   debuffTimeSize = 11, buffTimeSize = 9, debuffCountSize = 10, buffCountSize = 10,
                   debuffTimers = true, buffTimers = true, debuffShortTimers = false, buffShortTimers = false,
                   debuffSwipe = false, buffSwipe = false, debuffTips = true, buffTips = true, buffFilter = "all" },
    -- The pet's own rows: off by default, small to suit its frame, under it
    -- so they keep clear of the player frame above.
    petAuras = { debuffs = false, buffs = false, debuffSpot = "below", debuffGrow = "left", debuffX = 0, debuffY = 0,
                 buffSpot = "below", buffGrow = "right", buffX = 0, buffY = 0, debuffSize = 18, debuffFilter = "all",
                 maxDebuffs = 4, buffSize = 14, maxBuffs = 4,
                 debuffSpacing = 2, buffSpacing = 2, debuffRows = 1, buffRows = 1, debuffPerRow = 0, buffPerRow = 0,
                 debuffTimeSize = 10, buffTimeSize = 8, debuffCountSize = 9, buffCountSize = 9,
                 debuffTimers = true, buffTimers = true, debuffShortTimers = false, buffShortTimers = false,
                 debuffSwipe = false, buffSwipe = false, debuffTips = true, buffTips = true, buffFilter = "all" },
    -- The player frame's own aura rows, styled like the target's. Off by
    -- default, since the Buffs module shows yours. Both sit over the frame,
    -- clear of the cast bar and swing timers below, side by side: buffs from
    -- the left end, debuffs from the right. All debuffs on you form one group.
    playerAuras = { debuffs = false, buffs = false, debuffSpot = "above", debuffGrow = "left", debuffX = 0, debuffY = 0,
                    buffSpot = "above", buffGrow = "right", buffX = 0, buffY = 0, debuffSize = 26, maxDebuffs = 8,
                    buffSize = 16, maxBuffs = 8, debuffSpacing = 3, buffSpacing = 3, debuffRows = 2, buffRows = 2, debuffPerRow = 0, buffPerRow = 0,
                    debuffTimeSize = 12, buffTimeSize = 9, debuffCountSize = 10, buffCountSize = 10,
                    debuffFilter = "all", debuffTimers = true, buffTimers = true, debuffShortTimers = false, buffShortTimers = false,
                    debuffSwipe = false, buffSwipe = false, debuffTips = true, buffTips = true, buffFilter = "all" },
    -- Text sizes per frame. Party and raid share theirs.
    playerText = { name = 12, percent = 11, big = 20, power = 0 },
    targetText = { name = 12, percent = 11, big = 20, power = 0 },
    focusText = { name = 12, percent = 11, power = 0 },
    targettargetText = { name = 11, percent = 11, power = 0 },
    petText = { name = 11, percent = 11, power = 0 },
    -- slant: the angled end's width as a share of frame height (every frame).
    -- style: the frames' look, a key of ns.STYLES (UF.StyleOf). Each frame
    -- can pick its own, see STYLE_FRAMES below.
    look = { slant = 0.21, style = "daylight" },
    -- Every frame's colors (Colors.lua).
    colors = { health = "classGradient", mirrorGradient = true, healthColor = { 0.35, 0.75, 0.35 }, backBrightness = 0.4,
               healthGradient = DaylightUI.Style.DefaultStops(), powerGradient = DaylightUI.Style.DefaultStops(),
               power = "gradient", powerColor = { 0.3, 0.5, 0.95 }, name = "white",
               -- A warrior's own rage in a color per stance (Colors.lua).
               rageStance = false, rageBattle = { 0.95, 0.28, 0.2 }, rageDefensive = { 0.38, 0.6, 0.92 },
               rageBerserker = { 1.0, 0.6, 0.16 },
               threat = "health", threatColor = { 0.92, 0.2, 0.18 }, threatWarn = { 1.0, 0.55, 0.12 },
               healColor = { 0.55, 0.95, 0.6 }, healStyle = "flat", absorbColor = { 0.85, 0.92, 1.0 }, absorbStyle = "stripes", overheal = true,
               ownHealPaint = "heals", ownHealColor = { 0.5, 1, 0 }, healAbsorbs = false, healAbsorbColor = ink(INK.BAD),
               overshield = true, overshieldReverse = false, overshieldPaint = "shield",
               overshieldColor = { 0.85, 0.92, 1.0 }, overshieldStyle = "shield",
               dotTint = { 0, 0, 0, 0.45 },
               -- Ghost bar (UF.GhostOn): off, "health", "power" or "both"; how it goes and its wait in seconds.
               ghost = "off", ghostDrain = "drain", ghostDelay = 0.8,
               dispelMagic = { 0.25, 0.55, 0.95 }, dispelCurse = { 0.62, 0.3, 0.9 },
               dispelDisease = { 0.7, 0.5, 0.18 }, dispelPoison = { 0.3, 0.7, 0.25 },
               dead = { 0.42, 0.42, 0.44 }, offline = { 0.42, 0.42, 0.44 }, tapped = { 0.42, 0.42, 0.44 },
               hostile = { 0.85, 0.22, 0.20 }, neutral = { 0.95, 0.78, 0.25 }, friendly = { 0.30, 0.78, 0.32 },
               backMode = "dim", backColor = { 0.14, 0.14, 0.14 },
               -- How solid the empty part of every health and power bar is
               -- (Style.BAR_BACK_ALPHA is the classic value). Lower values also thin
               -- the frame's dark inside so the world shows through (UF.ApplyBack).
               backAlpha = 0.8 },
}

-- Each frame's own bar textures and fonts, set on its page (UF.MEDIA): health
-- and power bars (fill and background), and name / health / power text. Cast
-- bars, swing timer and combo points have their own. "general" means
-- General > Appearance.
ns.MEDIA_FRAMES = { "player", "target", "targettarget", "pet", "focus", "party", "raid", "partyPet" }
local G = "general"
for _, k in ipairs(ns.MEDIA_FRAMES) do
    ns.DEFAULTS[k].media = { health = G, healthBack = G, power = G, powerBack = G, nameFont = G, healthFont = G, powerFont = G }
    -- A frame with a level badge: its number's font. "general" uses the name font.
    if ns.DEFAULTS[k].levelCircle ~= nil then ns.DEFAULTS[k].media.levelFont = G end
end
-- The target's threat % tag. "general" uses the frame's health font.
ns.DEFAULTS.target.media.threatFont = G
for _, k in ipairs({ "playerCastbar", "targetCastbar", "focusCastbar", "partyCastbar", "swing", "druid" }) do
    ns.DEFAULTS[k].media = { bar = G, barBack = G, font = G }
end
-- Each cast bar's two texts, set on their own: the spell name and the time.
-- pos: left | center | right on the bar, x/y nudge it. The time shows the
-- time left ("left") or left out of the whole cast ("total").
ns.CAST_TEXTS = { "playerCastbar", "targetCastbar", "focusCastbar", "partyCastbar" }
for _, k in ipairs(ns.CAST_TEXTS) do
    local size = k == "partyCastbar" and 11 or 12
    ns.DEFAULTS[k].spell = { show = true, size = size, pos = "left", x = 0, y = 0, color = { 1, 1, 1 } }
    ns.DEFAULTS[k].time = { show = true, format = "left", size = size, pos = "right", x = 0, y = 0, color = { 1, 1, 1 } }
end
-- Who an enemy's cast is aimed at, a third text on the bars of anyone hostile.
-- color: "class" or "custom". you: "You" in youColor in place of your own name.
for _, k in ipairs({ "targetCastbar", "focusCastbar" }) do
    ns.DEFAULTS[k].target = { show = DaylightUI.ForGame(false, true), size = 11, pos = "right", x = 0, y = 0, color = "class", custom = { 1, 1, 1 },
                              you = true, youColor = { 1, 0.353, 0.29 } }
end
ns.DEFAULTS.combo.media = { bar = G, barBack = G }
-- A bar detached on its own (swing.bars.<hand>.detach) is a separate piece
-- with its own mover and these settings.
ns.SWING_BARS = { "main", "off", "ranged" }
ns.DEFAULTS.swing.bars = {}
for _, k in ipairs(ns.SWING_BARS) do
    ns.DEFAULTS.swing.bars[k] = { detach = false, visibility = "swinging", width = 204, height = 14, textSize = 12, showName = true,
                                  showTime = true, showIcon = false, slant = false, slantLeft = false, slantUnder = false, slantUnderLeft = false, ownAngle = false, lean = 0.21, reverseFill = false }
end

-- Each frame's own look on top of the shared one, set on its page: bar colors
-- ("global" means the Colors page) and its border, corners and shadow (own =
-- false uses General > Appearance). Raid tiles' border starts at half a
-- frame's, matching their General value.
ns.LOOK_FRAMES = { "player", "target", "targettarget", "pet", "focus", "party", "raid" }
for _, k in ipairs(ns.LOOK_FRAMES) do
    local d = ns.DEFAULTS[k]
    d.colorHealth, d.colorHealthCustom = "global", { 0.35, 0.75, 0.35 }
    d.colorHealthGradient = DaylightUI.Style.DefaultStops()
    if d.powerHeight then
        d.colorPower, d.colorPowerCustom = "global", { 0.3, 0.5, 0.95 }
        d.colorPowerGradient = DaylightUI.Style.DefaultStops()
        -- The line between the health and a power bar inside the frame, in
        -- pixels (0 to 20). No row sets it: another addon's look can.
        d.separatorPx = DaylightUI.Style.SEPARATOR_PX
    end
    -- The empty part of each bar: "global" follows the Colors page, "dim" a
    -- darker copy of the bar's color, "custom" one color. Opacity 0 to 1.
    for _, bar in ipairs(d.powerHeight and { "Health", "Power" } or { "Health" }) do
        d["back" .. bar], d["back" .. bar .. "Color"] = "global", { 0.14, 0.14, 0.14 }
        d["back" .. bar .. "Bright"], d["back" .. bar .. "Alpha"] = 0.4, 0.8
    end
    d.shell = { own = false, borderPx = k == "raid" and 4 or 8, cornerPx = 6, shadowPx = 4 }
end

-- The personal display's own look. Same shape, but "player" and "general" both
-- use the player frame's until it's given its own (Personal.lua).
do
    local d = ns.DEFAULTS.personal
    d.colorHealth, d.colorHealthCustom = "player", { 0.35, 0.75, 0.35 }
    d.colorPower, d.colorPowerCustom = "player", { 0.3, 0.5, 0.95 }
    d.colorHealthGradient, d.colorPowerGradient = DaylightUI.Style.DefaultStops(), DaylightUI.Style.DefaultStops()
    for _, bar in ipairs({ "Health", "Power" }) do
        d["back" .. bar], d["back" .. bar .. "Color"] = "global", { 0.14, 0.14, 0.14 }
        d["back" .. bar .. "Bright"], d["back" .. bar .. "Alpha"] = 0.4, 0.8
    end
    d.shell = { own = false, borderPx = 8, cornerPx = 6, shadowPx = 4 }
    d.media = { health = G, healthBack = G, power = G, powerBack = G, healthFont = G, powerFont = G }
    -- ownAngle: lean by its own angle, lean (the cut as a share of its
    -- height), instead of the shared Slant angle. angle: the older setting,
    -- above 0 for its own angle; upgrade step 21 moves it to the two above.
    d.ownAngle, d.lean, d.angle = false, 0.21, 0
    -- Its right and left ends flipped (bottom corner out), each on its own.
    d.slantUnder, d.slantUnderLeft = false, false
    -- The numbers on the bars, using the player frame's keys. Size 0 fits its bar.
    d.showPercent, d.healthText, d.percentSign, d.hideFullHealth = false, "percent", false, false
    d.healthTextPos, d.healthTextSize = "center", 0
    d.showPowerText, d.powerFormat, d.powerPercentSign, d.hideFullPower = false, "value", false, false
    d.powerTextPos, d.powerTextSize = "center", 0
end

-- Each end of a frame is set on its own (Options.EndRows): slant angles the
-- inner end (the one the bars fill toward), slantOuter the outer one, and
-- slantUnder / slantUnderOuter flip that end so its bottom corner sticks out.
-- ownAngle gives the frame its own angle, lean (the cut as a share of its
-- height); off, it follows the shared Slant angle (UF.FrameSlope).
-- Frames copied from these (raid sizes, arena, focus target, party targets)
-- take them along.
ns.END_FRAMES = { "player", "target", "targettarget", "pet", "focus", "party", "partyPet", "raid" }
for _, k in ipairs(ns.END_FRAMES) do
    local d = ns.DEFAULTS[k]
    d.slantOuter, d.slantUnder, d.slantUnderOuter = false, false, false
    d.ownAngle, d.lean = false, 0.21
end

-- The name tab's own look and placement (Daylight style; UF.TabLook, UF.PlaceTab).
-- own = false: half the frame's border, the frame's corners, General's shadow.
-- slant "frame" follows the frame's angled end. at = outer (past the portrait)
-- | middle | inner (clear of the angled end), nudged by x/y (up).
-- width = fit (the name) | full | fixed (widthPx). align positions the name.
-- color = dark | class | accent | custom (colorCustom): the tab's background (UF.TabColor).
ns.TAB_FRAMES = { "player", "target", "focus", "party", "pet" }
for _, k in ipairs(ns.TAB_FRAMES) do
    ns.DEFAULTS[k].tab = { own = false, borderPx = 4, cornerPx = 6, shadowPx = 4, slant = "frame",
                           at = "outer", x = 0, y = 0, width = "fit", widthPx = 90, align = "center",
                           color = "dark", colorCustom = { 0.35, 0.3, 0.4 } }
end

-- The frame styles (UF.StyleOf). A style is a set of pieces the frame code
-- asks about, never a name it checks for, so a new style is a new entry here
-- (and any piece it needs that isn't built yet):
--   label  its name in the options and the setup guide's cards
--   desc   one sentence for the Frame style row
--   row    the name and health number sit on a row above the bar (the name
--          tab without its look) instead of in the name tab
--   line   the power is a thin line hung under the frame instead of inside it
--   ring   the portrait's radius as a share of the whole frame (row, bar and
--          line), centered on it; nil = the frame's own size rule
--   backdrop  the portrait fills the frame behind the name, and health and
--          power are strips along its foot (stripHeight tall); the ring is off
--   sizes  each frame's own heights in this style; missing ones are Daylight's
-- style = "global" follows look.style. Each style keeps its own heights in
-- sizes. The live keys (height...) hold the shown style's values and sizesFor
-- says which (ns.SwapSizes), so sliders, samples and Design mode grips can keep
-- reading and writing them directly. ribbonGap: space between the bar and its
-- power line, in any style with a line.
ns.STYLES = {
    daylight = { label = "Daylight",
                 desc = "Daylight: the frame with its name in a tab above it and the power bar inside." },
    ribbon = { label = "Ribbon", row = true, line = true, ring = 0.56,
               desc = "Ribbon: a slim bar with the name and health floating above it and the power as a thin line under it.",
               sizes = {
                   player = { height = 24, powerHeight = 5, tabHeight = 16 },
                   target = { height = 24, powerHeight = 5, tabHeight = 16 },
                   focus = { height = 20, powerHeight = 4, tabHeight = 14 },
                   party = { height = 20, powerHeight = 4, tabHeight = 14, spacing = 48 },
               } },
}
ns.STYLE_ORDER = { "daylight", "ribbon" }
-- The health strip's height in a style with a backdrop.
local STRIP_HEIGHT = { player = 8, target = 8, focus = 6, party = 6 }
-- The frames that can take a style (spec.styled); the rest are always Daylight.
ns.STYLE_FRAMES = { "player", "target", "focus", "party" }
ns.SIZE_KEYS = { "height", "powerHeight", "tabHeight", "spacing" }
for _, k in ipairs(ns.STYLE_FRAMES) do
    local d = ns.DEFAULTS[k]
    d.style, d.sizesFor, d.ribbonGap = "global", "daylight", 2
    d.stripHeight = STRIP_HEIGHT[k]
    d.sizes = {}
    for _, style in ipairs(ns.STYLE_ORDER) do
        local own = ns.STYLES[style].sizes
        own = type(own) == "table" and own[k] or {}
        local t = {}
        for _, key in ipairs(ns.SIZE_KEYS) do
            if own[key] ~= nil then t[key] = own[key] else t[key] = d[key] end
        end
        d.sizes[style] = t
    end
end

-- Aura lists (AuraLists.lua): spells shared by every frame's aura rows. Each
-- row hides the Hidden list's spells and shows everything else until it picks
-- a show-only list. Debuff rows can also show only boss debuffs or leave out
-- the ones lasting longer than maxTime seconds (0 = any). timed: only auras
-- with a timer.
-- Hidden starts with Boosted Rest, the hour before a Camp Tent gives rested
-- experience again: a timer on a bonus, never something a frame needs.
ns.DEFAULTS.auraLists = { hidden = { name = "Hidden", mode = "hide", spells = "1229451" },
                          watch = { name = "Watch list", mode = "only", spells = "" } }
for _, t in ipairs({ ns.DEFAULTS.targetAuras, ns.DEFAULTS.focusAuras, ns.DEFAULTS.petAuras, ns.DEFAULTS.playerAuras,
                     ns.DEFAULTS.personal.auras }) do
    t.debuffHide, t.buffHide, t.debuffOnly, t.buffOnly = "hidden", "hidden", "none", "none"
    t.debuffBoss, t.debuffMaxTime = false, 0
    t.debuffTimed, t.buffTimed = false, false
end
for _, frame in ipairs({ "party", "raid" }) do
    for _, g in pairs(ns.DEFAULTS[frame].auras) do
        g.hide, g.only, g.boss, g.maxTime, g.timed = "hidden", "none", false, 0, false
    end
end

-- Icon borders (Auras.SetBorder), set on each frame: the look icons always
-- had. The custom color starts at the Daylight accent.
local function iconBorder()
    local a = DaylightUI.Style.ACCENT
    return { px = 2, debuff = "dispel", noType = "wine", buff = "plain", color = { a[1], a[2], a[3] }, glow = true }
end
ns.BORDER_FRAMES = { "targetAuras", "focusAuras", "playerAuras", "petAuras", "party", "raid" }
for _, key in ipairs(ns.BORDER_FRAMES) do ns.DEFAULTS[key].iconBorder = iconBorder() end
ns.DEFAULTS.personal.auras.iconBorder = iconBorder()

-- Raid setups by size (Raid.lua; the Raid 10, Raid 20 and Raid 40 pages).
-- 11 to 20 players use raid20 / raid20Text and 21 to 40 use raid40 / raid40Text,
-- built like the 10-player raid setup, unless follow is on (the default), in
-- which case raid's is used. The own setup starts as a copy of raid the first
-- time follow is turned off. Every size shares raid's switches, fade, textures
-- and fonts (RAID_SHARED), set on the Raid 10 page.
ns.RAID_SIZES = { 20, 40 }
ns.RAID_SHARED = { enabled = true, showInParty = true, fade = true, media = true, strata = true }
local function deep(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = deep(x) end
    return t
end
for _, n in ipairs(ns.RAID_SIZES) do
    local t = deep(ns.DEFAULTS.raid)
    t.follow, t.own = true, false
    t.ownSpot = false   -- its own spot and unlock handle (Raid.PlaceHolder)
    ns.DEFAULTS["raid" .. n] = t
    ns.DEFAULTS["raid" .. n .. "Text"] = deep(ns.DEFAULTS.raidText)
end

-- The focus's target: set up like the target of target (a small frame, power
-- bar off), angled the focus's way.
do
    ns.DEFAULTS.focustarget = deep(ns.DEFAULTS.targettarget)
    ns.DEFAULTS.focustargetText = deep(ns.DEFAULTS.targettargetText)
    for _, list in ipairs({ ns.MEDIA_FRAMES, ns.LOOK_FRAMES }) do
        list[#list + 1] = "focustarget"
    end
end

-- Your pet's target: set up like the target of target, off by default.
do
    ns.DEFAULTS.pettarget = deep(ns.DEFAULTS.targettarget)
    ns.DEFAULTS.pettarget.enabled = false
    ns.DEFAULTS.pettargetText = deep(ns.DEFAULTS.targettargetText)
    for _, list in ipairs({ ns.MEDIA_FRAMES, ns.LOOK_FRAMES }) do
        list[#list + 1] = "pettarget"
    end
end

-- Each party member's target (PartyTargets.lua): set up like the target of
-- target, off by default, beside its member (spot right|left|below|above,
-- past a party pet on the same side).
do
    local t = deep(ns.DEFAULTS.targettarget)
    t.enabled, t.width, t.height = false, 80, 20
    t.spot, t.x, t.y = "right", 0, 0
    ns.DEFAULTS.partyTarget = t
    ns.DEFAULTS.partyTargetText = deep(ns.DEFAULTS.targettargetText)
    ns.DEFAULTS.partyTargetText.name = 10
    for _, list in ipairs({ ns.MEDIA_FRAMES, ns.LOOK_FRAMES }) do
        list[#list + 1] = "partyTarget"
    end
end

-- Enemy flag carriers (Arena.lua), which the game exposes as arena units in a
-- battleground. One setup for all of them, built like the focus frame (its
-- look, texts and sizes), stacked spacing apart.
do
    local t = deep(ns.DEFAULTS.focus)
    t.spacing, t.showThreat, t.showLeader = 30, false, false
    ns.DEFAULTS.arena = t
    ns.DEFAULTS.arenaText = deep(ns.DEFAULTS.focusText)
    for _, list in ipairs({ ns.MEDIA_FRAMES, ns.LOOK_FRAMES, ns.TAB_FRAMES, ns.STYLE_FRAMES }) do
        list[#list + 1] = "arena"
    end
end

-- Retail has boss frames (Boss.lua), and its arena units are your opponents in an
-- arena. Both are built like the focus frame, and have its cast bar (spot: the
-- side it stands on when it's beside its frame) and its aura rows too. direction:
-- the way the frames stack (Stacks.GROW).
if DaylightUI.IS_RETAIL then
    local t = deep(ns.DEFAULTS.focus)
    t.showLeader, t.showPvP = false, false
    ns.DEFAULTS.boss = t
    ns.DEFAULTS.bossText = deep(ns.DEFAULTS.focusText)
    for _, list in ipairs({ ns.MEDIA_FRAMES, ns.LOOK_FRAMES, ns.TAB_FRAMES, ns.STYLE_FRAMES }) do
        list[#list + 1] = "boss"
    end
    for _, k in ipairs({ "boss", "arena" }) do
        local d = ns.DEFAULTS[k]
        d.width, d.spacing, d.direction = 190, 40, "down"
        -- One handle can't place five bars or portraits, so those stay on the frame.
        d.powerAt, d.portraitAt = nil, nil
        ns.DEFAULTS[k .. "Castbar"] = deep(ns.DEFAULTS.focusCastbar)
        ns.DEFAULTS[k .. "Castbar"].spot = "left"
        ns.DEFAULTS[k .. "Auras"] = deep(ns.DEFAULTS.focusAuras)
        ns.CAST_TEXTS[#ns.CAST_TEXTS + 1] = k .. "Castbar"
        ns.BORDER_FRAMES[#ns.BORDER_FRAMES + 1] = k .. "Auras"
    end
    -- Beside an arena opponent (ArenaParts.lua): their trinket, the crowd control
    -- on them and their diminishing returns, then the rows with their spec before
    -- the match and while they're out of sight.
    local a = ns.DEFAULTS.arena
    a.trinket = { show = true, size = 24, x = 0, y = 0 }
    a.cc = { show = true, size = 30, x = 0, y = 0 }
    a.dr = { show = true, size = 16, x = 0, y = 0 }
    a.showPrep, a.showUnseen = true, true
    a.spacing = 50   -- room for the diminishing returns under each frame
end

-- Which frame strata each piece draws in, so a player can say which one sits
-- on top where two overlap. A cast bar or swing timer hung under a frame draws
-- with that frame instead (Units.lua, ns.ApplyStrata). The personal display
-- has always sat low, under the other frames.
ns.STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG" }
ns.STRATA_LABELS = { BACKGROUND = "Background", LOW = "Low", MEDIUM = "Medium", HIGH = "High", DIALOG = "Dialogue" }
ns.STRATA_FRAMES = { "player", "target", "targettarget", "pet", "pettarget", "focus", "focustarget", "party", "partyTarget", "raid", "arena",
                     "personal", "playerCastbar", "targetCastbar", "focusCastbar", "swing", "healerMana" }
if ns.DEFAULTS.boss then table.insert(ns.STRATA_FRAMES, "boss") end
for _, k in ipairs(ns.STRATA_FRAMES) do
    ns.DEFAULTS[k].strata = k == "personal" and "LOW" or "MEDIUM"
end
-- The target's and focus's cast bars draw with their frame by default, wherever
-- they stand ("FRAME"); a strata of their own can still be picked.
ns.CASTBAR_STRATA_LABELS = { FRAME = "Same as frame" }
for k, v in pairs(ns.STRATA_LABELS) do ns.CASTBAR_STRATA_LABELS[k] = v end
ns.CASTBAR_STRATA = { "FRAME", "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG" }
for _, k in ipairs({ "targetCastbar", "focusCastbar", "bossCastbar", "arenaCastbar" }) do
    if ns.DEFAULTS[k] then ns.DEFAULTS[k].strata = "FRAME" end
end

-- Bar animation (the core's BarFx.lua) per bar, set on each page: a frame's
-- health and power, each cast bar, the swing timers. Off here; a new setup
-- starts them in Flow (BarFx.HOMES), raid tiles and nameplates aside.
ns.BARFX_FRAMES = { "player", "target", "focus", "pet", "targettarget", "focustarget", "pettarget", "party", "partyPet", "partyTarget",
                    "raid", "raid20", "raid40", "arena", "personal" }
if ns.DEFAULTS.boss then table.insert(ns.BARFX_FRAMES, "boss") end
for _, k in ipairs(ns.BARFX_FRAMES) do
    ns.DEFAULTS[k].barFx = { health = DaylightUI.BarFx.Defaults(), power = DaylightUI.BarFx.Defaults() }
end
for _, k in ipairs({ "playerCastbar", "targetCastbar", "focusCastbar", "partyCastbar", "bossCastbar", "arenaCastbar", "swing", "druid" }) do
    if ns.DEFAULTS[k] then ns.DEFAULTS[k].barFx = DaylightUI.BarFx.Defaults() end
end

-- Retail's class resources, one settings table each (ResourceKinds.lua).
if DaylightUI.IS_RETAIL then
    ns.DEFAULTS.resources = {}
    for _, kind in ipairs(DaylightUI.ResourceKinds.LIST) do ns.DEFAULTS.resources[kind.id] = DaylightUI.ResourceKinds.Defaults(kind) end
end

-- A piece's own border (its shell with own on) also has its own opacity,
-- Border color and Shadow color, starting from General's defaults.
-- Every piece has a Border glow menu of its own, whichever border it wears:
-- the body's (and a cast bar's, the swing timer's...) lives in its shell
-- table, the power bar's, the portrait's and the aura icons' beside it.
do
    local gd = DaylightUI.DB.GENERAL_DEFAULTS
    local glow = DaylightUI.DB.GlowDefaults
    local function colorsIn(t)
        local framed = type(t.shell) == "table" and type(t.shell.own) == "boolean"
        for k, v in pairs(t) do
            if type(v) == "table" then
                if k == "shell" and type(v.own) == "boolean" then
                    v.borderAlpha = gd.borderAlpha
                    v.borderColor, v.borderCustom = gd.borderColor, DaylightUI.DB.Copy(gd.borderCustom)
                    v.shadowColor, v.shadowCustom = gd.shadowColor, DaylightUI.DB.Copy(gd.shadowCustom)
                    glow(v)
                else
                    if k == "iconBorder" then glow(v) end
                    colorsIn(v)
                end
            end
        end
        if framed and t.powerHeight ~= nil then t.glowPower = glow() end
        if framed and t.portrait ~= nil then t.glowPortrait = glow() end
    end
    colorsIn(ns.DEFAULTS)
end

-- Every row of aura icons also has a direction of its own for the spots off a corner
-- (Spots.CORNER_GROW_ORDER), where its plain one doesn't count.
do
    local function corners(t)
        local add = {}
        for k, v in pairs(t) do
            if type(v) == "table" then corners(v)
            elseif k == "grow" then add.cornerGrow = "out"
            elseif k == "buffGrow" or k == "debuffGrow" then add[(k:gsub("Grow$", "CornerGrow"))] = "out" end
        end
        for k, v in pairs(add) do t[k] = v end
    end
    corners(ns.DEFAULTS)
end
