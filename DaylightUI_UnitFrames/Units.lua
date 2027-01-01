-- Builds the unit frames (player, target, target of target, pet, focus), both
-- cast bars and the target auras, registers them with the core, and keeps them
-- in sync with settings and the game. Party and raid are group headers
-- (Party.lua, Raid.lua). All protected work goes through DaylightUI.AfterCombat.

local _, ns = ...
local DUI = DaylightUI
local isSecret = DUI.IsSecret
local UF, CB, Auras, Blizzard = ns.UF, ns.CastBar, ns.Auras, ns.Blizzard

ns.SPECS = {
    { unit = "player", label = "Player", power = true, slant = "right", tab = true, portrait = true, combat = true, styled = true,
      default = { "BOTTOM", nil, "BOTTOM", -200, 240 } },
    { unit = "target", label = "Target", power = true, slant = "left", tab = true, marker = true, classification = true,
      portrait = true, range = true, threat = true, threatTag = true, dots = true, arrive = true, styled = true,
      level = 30,   -- so the target of target beside it draws fully under its ring (its parts reach its own +15)
      default = { "BOTTOM", nil, "BOTTOM", 200, 240 } },
    { unit = "targettarget", label = "Target of Target", compact = true, power = true, slant = "left", poll = 0.1, range = true, portrait = true,
      default = { "LEFT", "DaylightUIFrame_target", "RIGHT", 48, 0 } },
    { unit = "pet", label = "Pet", compact = true, power = true, slant = "right", tab = true, portrait = true,
      default = { "TOPLEFT", "DaylightUIFrame_player", "BOTTOMLEFT", 30, -36 } },
    -- Who your pet is attacking (a hunter's or warlock's pet). It sits on the
    -- pet's outer side, angled to mirror it: the player's cast bar and swing
    -- timers hang down over the other side.
    { unit = "pettarget", label = "Pet Target", compact = true, power = true, slant = "left", poll = 0.1, range = true, portrait = true,
      default = { "RIGHT", "DaylightUIFrame_pet", "LEFT", -48, 0 } },
    { unit = "focus", label = "Focus", power = true, slant = "right", tab = true, marker = true, portrait = true,
      range = true, threat = true, styled = true,
      default = { "LEFT", nil, "LEFT", 300, 0 } },
    -- Who your focus is targeting (the game's own focus frame has this too).
    { unit = "focustarget", label = "Focus Target", compact = true, power = true, slant = "right", poll = 0.1, range = true, portrait = true,
      default = { "LEFT", "DaylightUIFrame_focus", "RIGHT", 48, 0 } },
}


-- The settings and text sizes a frame reads (flag carriers share "arena").
function ns.ConfigFor(db, spec)
    local key = UF.FrameKey(spec)
    return db[key], db[key .. "Text"]
end

-- "Copy from" on each frame's page: the frames that can be copied, by settings
-- key, and what a copy leaves alone: the frame's switch, fade, and group
-- layout and sorting (plus a raid size's own follow).
ns.COPY_FRAMES = { "player", "target", "focus", "targettarget", "focustarget", "pet", "pettarget", "party", "partyTarget", "raid", "raid20", "raid40", "arena" }
if ns.DEFAULTS.boss then table.insert(ns.COPY_FRAMES, "boss") end
ns.COPY_KEEP = { enabled = true, showInParty = true, fade = true, follow = true, own = true,
                 direction = true, perLine = true, groupSpacing = true, sortBy = true, groups = true,
                 hideSelf = true, showSolo = true, growUp = true, growLeft = true, growCenter = true, ownSpot = true, strata = true }

local function deepCopy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = deepCopy(x) end
    return t
end

-- The settings key a frame's page edits. A raid size that follows Raid 10
-- uses Raid 10's.
local function copyKey(d, key)
    local size = tonumber(string.match(key, "^raid(%d+)$"))
    if size then return ns.Raid.KeyFor(d, size) end
    return key
end

-- Copies to frame every setting (and text size) it shares with frame from,
-- except ns.COPY_KEEP. A raid size with its own setup never takes the settings
-- all raid sizes share (RAID_SHARED, Raid 10's).
function ns.CopyFrame(from, to)
    local d = ns.module and ns.module.db
    if type(d) ~= "table" then return false end
    from, to = copyKey(d, from), copyKey(d, to)
    if from == to or type(d[from]) ~= "table" or type(d[to]) ~= "table" then return false end
    local shared = string.find(to, "^raid%d") and ns.RAID_SHARED or {}
    local t = deepCopy(d[to])
    for k, v in pairs(d[from]) do
        if t[k] ~= nil and not ns.COPY_KEEP[k] and not shared[k] then t[k] = deepCopy(v) end
    end
    local text = deepCopy(d[to .. "Text"] or {})
    for k, v in pairs(d[from .. "Text"] or {}) do
        if text[k] ~= nil then text[k] = deepCopy(v) end
    end
    DUI.DB.SetPath(d, to .. "Text", text)
    DUI:Set("UnitFrames", to, t)
    return true
end

-- Each style keeps its own heights (Defaults.lua, sizes) and the live keys hold
-- the shown style's. When a frame's style changes (its own pick, the global
-- one, or a profile switch) it stores them and loads the other style's.
-- Returns true when anything changed.
function ns.SwapSizes(db)
    local moved = false
    for _, key in ipairs(ns.STYLE_FRAMES) do
        local cfg = db[key]
        local want = type(cfg) == "table" and ns.UF.StyleOf(cfg)
        -- A style that's gone (its plugin off) still names the heights the
        -- live keys hold, so they're stored under it and Daylight's come back.
        local was = want and (type(cfg.sizesFor) == "string" and cfg.sizesFor or "daylight")
        if want and want ~= was and type(cfg.sizes) == "table" then
            local away, take = cfg.sizes[was] or {}, cfg.sizes[want] or {}
            cfg.sizes[was] = away
            for _, k in ipairs(ns.SIZE_KEYS) do
                if cfg[k] ~= nil then away[k] = cfg[k] end
                if take[k] ~= nil then cfg[k] = take[k] end
            end
            cfg.sizesFor = want
            moved = true
        end
    end
    return moved
end

-- Whether a style is offered on a frame (player, target, focus, party). Every
-- style is, except a plugin's made for some frames only (its frames). frame
-- nil asks about the style for every frame, which such a style never is.
function ns.StyleFits(key, frame)
    local style = ns.STYLES[key]
    if not style then return false end
    if not style.frames then return true end
    return frame ~= nil and style.frames[frame] == true
end

-- Plugins' frame styles (DaylightUI.API's AddFrameStyle), taken into
-- ns.STYLES after the shipped ones. Each frame's heights in that style become
-- defaults (Daylight's where the plugin gave none) and are filled into the
-- saved settings, as any default is at login.
function ns.TakePluginStyles()
    local R = DUI.APIReport
    local list = type(R) == "table" and R.FrameStyles and R.FrameStyles() or {}
    for _, s in ipairs(list) do
        local style = ns.STYLES[s.key]
        if not style then
            style = { plugin = s.owner }
            ns.STYLES[s.key] = style
            ns.STYLE_ORDER[#ns.STYLE_ORDER + 1] = s.key
        end
        style.label, style.desc = s.label, s.desc or s.label
        style.row, style.line, style.ring = s.row, s.line, s.ring
        style.rowAlways, style.rowNumber, style.lineEnds, style.frames = s.rowAlways, s.rowNumber, s.lineEnds, s.frames
        local db = ns.module and ns.module.db
        for _, k in ipairs(ns.STYLE_FRAMES) do
            -- A style made for some frames keeps no heights for the others.
            if ns.StyleFits(s.key, k) then
                local d = ns.DEFAULTS[k]
                local own = s.sizes[k] or {}
                local t = {}
                for _, key in ipairs(ns.SIZE_KEYS) do
                    if own[key] ~= nil then t[key] = own[key] else t[key] = d.sizes.daylight[key] end
                end
                d.sizes[s.key] = t
                local cfg = type(db) == "table" and db[k]
                if type(cfg) == "table" and type(cfg.sizes) == "table" then
                    local saved = type(cfg.sizes[s.key]) == "table" and cfg.sizes[s.key] or {}
                    cfg.sizes[s.key] = DUI.DB.MergeDefaults(saved, t)
                end
            end
        end
    end
    if ns.StyleRowsChanged then ns.StyleRowsChanged() end
end
-- Draws the portrait of every shown frame and tile again, or only those with a
-- unit that wants(f) says yes to.
function ns.RedrawPortraits(wants)
    local function one(f)
        if not f:IsShown() then f.paintedWho = nil return end
        local real = not f.test and type(f.unitToken) == "string" and UnitExists(f.unitToken)
        if wants then
            if real and wants(f) then UF.UpdatePortrait(f) end
        elseif f.test or real then
            UF.UpdatePortrait(f)
        end
    end
    for _, f in pairs(ns.frames or {}) do one(f) end
    for _, b in ns.Group.Buttons() do one(b) end
    ns.Stacks.Each(one)
    for _, b in ipairs(ns.PartyTargets.buttons) do one(b) end
end

-- A plugin's NPC portraits or class icons arriving or changing redraw every portrait.
for _, event in ipairs({ "NpcPortraitsChanged", "ClassIconsChanged" }) do
    DUI.On(event, function()
        if ns.module then ns.Refresh(ns.module, "portraits") end
    end)
end
DUI.On("FrameStylesChanged", function()
    DUI.SafeCall(ns.TakePluginStyles)
    if ns.module then DUI.AfterCombat(function() ns.Refresh(ns.module) end, "UnitFrames.frameStyles") end
end)

-- A style pick from the options (look.style, <frame>.style): written, heights
-- swapped, then set once more through DUI:Set so the frames and the open page
-- redraw with the new heights already in place.
function ns.SetStyle(path, value)
    local db = ns.module and ns.module.db
    if type(db) ~= "table" then return end
    DUI.DB.SetPath(db, path, value)
    ns.SwapSizes(db)
    DUI:Set("UnitFrames", path, value)
end

-- Text sizes from when the main frames shared one set (db.text). Each frame
-- takes the ones that were changed. The small frames drew their names at the
-- health text's size.
function ns.MigrateText(db)
    local old = db.text
    if type(old) ~= "table" then return end
    for _, key in ipairs({ "name", "percent", "big" }) do
        local v = old[key]
        if v ~= nil then
            for _, unit in ipairs({ "player", "target", "focus" }) do db[unit .. "Text"][key] = v end
            if key == "percent" then
                for _, unit in ipairs({ "targettarget", "pet" }) do
                    db[unit .. "Text"].name, db[unit .. "Text"].percent = v, v
                end
            end
            old[key] = nil
        end
    end
end

-- Raid tiles drew their names at the health text's size.
function ns.MigrateRaidText(db)
    local r = db.raidText
    if r.migrated then return end
    r.migrated = true
    if r.percent ~= ns.DEFAULTS.raidText.percent and r.name == ns.DEFAULTS.raidText.name then r.name = r.percent end
end

ns.frames = {}

-- Protected, so only call through DUI.AfterCombat.
function ns.SetEnabled(f, enabled)
    if f.spec.unit == "player" then
        f:SetShown(enabled)
        return
    end
    ns.Release(f)
    if not enabled or (f.spec.unit == "pet" and ns.Vehicle.HidesPet()) then
        f:Hide()
    elseif f.spec.arrive then
        ns.Arrive.Watch(f)   -- it leaves the way it came (Arrive.lua)
    else
        RegisterUnitWatch(f)
    end
end

-- Stops whatever shows and hides a frame, so test mode can take over.
-- Protected, out of combat only.
function ns.Release(f)
    UnregisterUnitWatch(f)
    UnregisterStateDriver(f, "visibility")
    if f.spec.arrive then
        ns.Arrive.Stop(f)
        f:EnableMouse(true)
    end
end

-- Aura rows sit beside a frame's name tab, so they refit when the tab does.
-- Only what AuraGroups.Box reads off the frame counts. The tab's width doesn't,
-- since a name or flag change resizes it often. Settings changes place the
-- rows themselves (ns.Refresh). setOf() returns the frame's set, or nil.
function ns.RefitOnTab(frame, setOf)
    local placed, now = {}, {}
    frame.onTabSized = function(f)
        local set = setOf()
        if not set then return end
        local tab = f.tab
        now[1], now[2], now[3], now[4] = tab ~= nil and tab:IsShown() == true, f.tabHeight or 0, f:GetWidth(), f:GetHeight()
        now[5], now[6], now[7], now[8] = f.cut or 0, f.tabInset or 0, f.ringInset or 0, f.ringReach or 0
        now[9], now[10], now[11], now[12] = f.cornerMode == true, set.aboveLift or 0, set.buffDrop or 0, set.frameCfg or false
        now[13], now[14], now[15] = f.foot or 0, f.tabAt or "outer", f.tabY or 0
        local same = true
        for i = 1, 15 do
            if placed[i] ~= now[i] then same = false; placed[i] = now[i] end
        end
        if not same then Auras.Place(set, f) end
    end
end

-- The room kept above and below the target for what sits there, so its aura
-- rows land past it. Returns aboveLift, buffDrop (read by Auras.Place), and the
-- room for the pips alone, which its cast bar hangs from. Its page preview
-- asks the same, so rows sit where they do in game.
function ns.TargetAuraRoom(db)
    local cc, tc = db.combo, db.targetCastbar
    local onTarget = ns.combo and cc.enabled and cc.anchor == "target"
    local above = cc.side == "above"
    local pips = (onTarget and not above) and (ns.Combo.Height(cc) + 4 - (cc.y or 0)) or 0
    local lift = (onTarget and above) and ns.Combo.Lift(cc) or 0
    local at, room = CB.At("target", tc), tc.height + CB.AT_GAP
    if tc.enabled and at == "above" then return lift + room, pips, pips end
    if tc.enabled and (at == "below" or at == "slide") then return lift, pips + room, pips end
    return lift, pips, pips
end

-- Parts that fade with frame f without being its pieces (f.fadeKids): aura
-- rows, since the game's containers don't pass alpha on, and cast bars.
function ns.FadeWith(f, ...)
    f.fadeKids = f.fadeKids or {}
    for i = 1, select("#", ...) do
        local part = select(i, ...)
        if part and part.fadeOf ~= f then
            part.fadeOf = f
            f.fadeKids[#f.fadeKids + 1] = part
        end
    end
end

-- The player frame's own buffs and debuffs (settings playerAuras, off by
-- default). The client's containers are created the first time a row is turned
-- on, so players who leave them off pay nothing. Rows sit exactly where the
-- settings and the page preview put them, nothing pushes them.
-- Protected parent, so only call through DUI.AfterCombat.
function ns.PlacePlayerAuras(db)
    local a, f = db.playerAuras, ns.frames.player
    if not (a and f) then return end
    if not ns.playerAuras and (a.debuffs or a.buffs) then
        ns.playerAuras = Auras.Create(f, "right", "player", a)
        if ns.playerAuras then
            ns.RefitOnTab(f, function() return ns.playerAuras end)
            ns.FadeWith(f, ns.playerAuras.debuffs, ns.playerAuras.buffs)
        end
    end
    local set = ns.playerAuras
    if not set then return end
    Auras.Apply(set, a)
    Auras.Place(set, f, db.player)
end

-- The focus's own buffs and debuffs (settings focusAuras, off by default),
-- made the first time a row is on, like the player's. A cast bar above or
-- below the focus pushes that side's rows out, as on the target.
function ns.FocusAuraRoom(db)
    local fc = db.focusCastbar
    local at, room = CB.At("focus", fc), fc.height + CB.AT_GAP
    if fc.enabled and at == "above" then return room, 0 end
    if fc.enabled and (at == "below" or at == "slide") then return 0, room end
    return 0, 0
end

-- Protected parent, so only call through DUI.AfterCombat.
function ns.PlaceFocusAuras(db)
    local a, f = db.focusAuras, ns.frames.focus
    if not (a and f) then return end
    if not ns.focusAuras and (a.debuffs or a.buffs) then
        ns.focusAuras = Auras.Create(f, "right", "focus", a)
        if ns.focusAuras then
            ns.RefitOnTab(f, function() return ns.focusAuras end)
            ns.FadeWith(f, ns.focusAuras.debuffs, ns.focusAuras.buffs)
        end
    end
    local set = ns.focusAuras
    if not set then return end
    Auras.Apply(set, a)
    set.aboveLift, set.buffDrop = ns.FocusAuraRoom(db)
    Auras.Place(set, f, db.focus)
end

-- The pet's own buffs and debuffs (settings petAuras, off by default), made
-- the first time a row is on, like the player's.
-- Protected parent, so only call through DUI.AfterCombat.
function ns.PlacePetAuras(db)
    local a, f = db.petAuras, ns.frames.pet
    if not (a and f) then return end
    if not ns.petAuras and (a.debuffs or a.buffs) then
        ns.petAuras = Auras.Create(f, "right", "pet", a)
        if ns.petAuras then
            ns.RefitOnTab(f, function() return ns.petAuras end)
            ns.FadeWith(f, ns.petAuras.debuffs, ns.petAuras.buffs)
        end
    end
    local set = ns.petAuras
    if not set then return end
    Auras.Apply(set, a)
    Auras.Place(set, f, db.pet)
end

-- How far a changed setting reaches. A frame's own keys (player.*,
-- playerText.*) only lay out that frame, since each layout reads only its own.
-- Cast bar, swing, combo and aura row keys affect the five frames, and a party
-- key the party too. Anything else, or no path (a style or profile change),
-- also covers the raid's 40 tiles. A dragged slider goes through here every
-- frame. A refresh queued during combat keeps the widest scope requested.
local ONE, FRAMES, NO_RAID, ALL = 1, 2, 3, 4
local REACH = { playerCastbar = FRAMES, targetCastbar = FRAMES, focusCastbar = FRAMES, swing = FRAMES, druid = FRAMES,
                targetAuras = FRAMES, playerAuras = FRAMES, focusAuras = FRAMES, petAuras = FRAMES, combo = FRAMES, personal = ONE, resources = ONE,
                arena = FRAMES, arenaText = FRAMES, arenaCastbar = FRAMES, arenaAuras = FRAMES,
                boss = FRAMES, bossText = FRAMES, bossCastbar = FRAMES, bossAuras = FRAMES,
                party = NO_RAID, partyText = NO_RAID, partyCastbar = NO_RAID, partyPet = NO_RAID, partyPetText = NO_RAID,
                partyTarget = NO_RAID, partyTargetText = NO_RAID,
                -- The leader drawer and pull timer redo themselves at the end of every refresh.
                leader = ONE, pull = ONE, healerMana = ONE }
local UNIT_OF = {}
for _, spec in ipairs(ns.SPECS) do
    UNIT_OF[spec.unit], UNIT_OF[spec.unit .. "Text"] = spec.unit, spec.unit
end
local pendingReach, pendingUnits = 0, {}

-- A saved strata, or the default when it's missing or unknown.
function ns.StrataOf(cfg, fallback)
    local s = type(cfg) == "table" and cfg.strata
    if type(s) == "string" and ns.STRATA_LABELS[s] then return s end
    return fallback or "MEDIUM"
end

-- Puts each frame in the strata its page picks. Children follow their parent,
-- so the holders carry the party, raid and PvP frames. Cast bars and the swing
-- timer pick theirs as they lay out, since a bar hung under a frame draws with
-- that frame. Unit frames are protected, so this runs out of combat (Refresh).
function ns.ApplyStrata(db)
    for _, spec in ipairs(ns.SPECS) do
        local f = ns.frames[spec.unit]
        local s = ns.StrataOf(db[spec.unit])
        for _, piece in ipairs(f and f.pieces or {}) do piece:SetFrameStrata(s) end
    end
    local holders = { { ns.Party.holder, db.party }, { ns.Raid.holder, db.raid }, { ns.RaidPets.holder, db.raid } }
    for _, S in ipairs(ns.Stacks.list) do holders[#holders + 1] = { S.holder or false, db[S.key] } end
    for _, h in ipairs(holders) do
        if h[1] then h[1]:SetFrameStrata(ns.StrataOf(h[2])) end
    end
    if ns.Personal.frame then ns.Personal.frame:SetFrameStrata(ns.StrataOf(db.personal, "LOW")) end
    if ns.HealerMana.holder then ns.HealerMana.holder:SetFrameStrata(ns.StrataOf(db.healerMana)) end
    for _, p in ipairs(ns.PartyTargets.buttons) do p:SetFrameStrata(ns.StrataOf(db.partyTarget)) end
end

-- A bar animation change (or a profile or style change) puts every animated
-- bar in step, cast and swing bars and samples too (the core's BarFx).
local pendingFx = false
-- hold: only note what needs redrawing; the next call without it redraws
-- everything noted so far at once.
function ns.Refresh(mod, path, hold)
    local top = type(path) == "string" and string.match(path, "^[^%.]+")
    if not top or string.find(path, "barFx", 1, true) then pendingFx = true end
    local unit = top and UNIT_OF[top]
    if unit then pendingUnits[unit] = true end
    pendingReach = math.max(pendingReach, unit and ONE or (top and REACH[top]) or ALL)
    if hold then return end
    DUI.AfterCombat(function()
        local reach, units = pendingReach, pendingUnits
        pendingReach, pendingUnits = 0, {}
        local db = mod.db
        ns.SwapSizes(db)
        ns.ApplyStrata(db)
        UF.ConfigureColors(db.colors)
        ns.UnitSpec.Watch(db.portraits)
        UF.SLANT = tonumber(db.look and db.look.slant) or 0.21
        CB.Configure(db.casts, db.targetCasts)
        for _, spec in ipairs(ns.SPECS) do
            if reach >= FRAMES or units[spec.unit] then
                local f = ns.frames[spec.unit]
                local cfg, text = ns.ConfigFor(db, spec)
                UF.WearIcons(f, db.portraits)
                f.rangeFade = spec.range and db.range.enabled or false
                f.rangeAlpha = UF.RangeAlpha(db.range, false)
                f.rangePick = UF.RangePick(db.range)
                UF.Layout(f, cfg, text)
                ns.PlaceOwnFades(f)
                local on = cfg.enabled
                ns.SetEnabled(f, on)
                UF.UpdateAll(f, true)
                DUI.APIReport.Styled("unit", f, false)
                -- A new style: the frame arrives in its new shape (Arrive.lua).
                if f.restyled and f:IsShown() then ns.Arrive.Start(f) end
            end
        end
        if reach >= FRAMES then
            for _, S in ipairs(ns.Stacks.list) do S:Layout(db) end
        end
        if reach >= ALL then ns.Raid.LayoutNow(db) end
        if reach >= NO_RAID then
            ns.Party.group:Layout(db.party, db.partyText, db.range)
            for _, b in ipairs(ns.Party.group.buttons) do
                if b.restyled and b:IsShown() then ns.Arrive.Start(b, "UnitFrames.party") end
            end
        end
        ns.WatchMana(db)
        ns.Leader.Apply(db)
        ns.Pull.Apply(db)
        -- The party's first frame starts at the same height regardless of its
        -- height (the default spot is the holder's top-left).
        local pm = DUI.Movers.Get("unitframes.party")
        if pm and pm.default then pm.default[5] = ns.Party.DefaultY(db.party) end
        -- The target's cast bar: inside its frame, or its own bar (above or
        -- below the frame, or on its own mover).
        local tc = db.targetCastbar
        local tAt = CB.At("target", tc)
        local tSlides = tAt == "slide"
        local _, _, tPips = ns.TargetAuraRoom(db)
        CB.Layout(ns.targetCastbar, { enabled = tc.enabled and tAt == "power", spell = tc.spell, time = tc.time, target = tc.target,
                                      insideTextSize = tc.insideTextSize, insideTextX = tc.insideTextX, insideTextY = tc.insideTextY }, db.target)
        CB.Layout(ns.targetCastbarFree, { enabled = tc.enabled and tAt ~= "power", at = tAt, x = tc.x, y = tc.y, drop = (tSlides or tAt == "below") and tPips or 0,
                                          width = tc.width, fitFrame = tc.fitFrame, height = tc.height, showIcon = tc.showIcon, slant = tSlides or tc.slant, slantLeft = tc.slantLeft, slantUnder = not tSlides and tc.slantUnder, slantUnderLeft = not tSlides and tc.slantUnderLeft, ownAngle = tc.ownAngle, lean = tc.lean,
                                          spell = tc.spell, time = tc.time, target = tc.target, reverseFill = tc.reverseFill, strata = tc.strata, shell = tc.shell })
        DUI.Movers.Suspend("unitframes.targetCastbar", tAt ~= "free")
        local fc = db.focusCastbar
        local fAt = CB.At("focus", fc)
        CB.Layout(ns.focusCastbar, { enabled = fc.enabled and fAt == "power", spell = fc.spell, time = fc.time, target = fc.target }, db.focus)
        local fSlides = fAt == "slide"
        CB.Layout(ns.focusCastbarFree, { enabled = fc.enabled and fAt ~= "power", at = fAt, x = fc.x, y = fc.y,
                                         width = fc.width, fitFrame = fc.fitFrame, height = fc.height, showIcon = fc.showIcon, slant = fSlides or fc.slant, slantLeft = fc.slantLeft, slantUnder = not fSlides and fc.slantUnder, slantUnderLeft = not fSlides and fc.slantUnderLeft, ownAngle = fc.ownAngle, lean = fc.lean,
                                         spell = fc.spell, time = fc.time, target = fc.target, reverseFill = fc.reverseFill, strata = fc.strata, shell = fc.shell })
        DUI.Movers.Suspend("unitframes.focusCastbar", fAt ~= "free")
        -- The display first, since your cast bar and swing bars on their own may follow it.
        ns.Personal.Layout(db.personal)
        -- Retail's class resources, after the frame and the display they sit on.
        ns.Resources.Layout(db)
        ns.PowerBar.RegenApply()
        -- The druid form bars before the cast bar, which hangs past them.
        ns.DruidBars.Layout(db.druid)
        CB.Layout(ns.playerCastbar, db.playerCastbar)
        CB.PipsUp(ns.playerCastbar, ns.DruidBars.Room() > 0)
        ns.Swing.Layout(ns.swing, db.swing, ns.playerCastbar, db.playerCastbar)
        ns.HealerMana.Layout(db.healerMana)
        ns.Personal.Dock()
        ns.Personal.PlaceAuras()
        Auras.Apply(ns.auras, db.targetAuras)
        -- The target's auras clear the combo points (rogues, druids): the buffs
        -- under it, or the rows above it when the pips sit above. A cast bar
        -- above or below the frame pushes that side's rows out too.
        if ns.auras then
            local pips
            ns.auras.aboveLift, ns.auras.buffDrop, pips = ns.TargetAuraRoom(db)
            -- A druid's points only show in cat form: the rows close up without them.
            local cc = db.combo
            local side, room
            if ns.combo and ns.combo.class == "DRUID" and cc.enabled and cc.anchor == "target" then
                if cc.side == "above" then side, room = "above", ns.Combo.Lift(cc) else side, room = "below", pips end
            end
            Auras.SlideRoom(ns.auras, ns.frames.target, side, room)
        end
        Auras.Place(ns.auras, ns.frames.target, db.target)
        ns.PlacePlayerAuras(db)
        ns.PlaceFocusAuras(db)
        ns.PlacePetAuras(db)
        ns.Combo.Layout(ns.combo, db.combo)
        ns.Happiness.Layout(ns.happiness, db.pet)
        Blizzard.Apply(db)
        DUI.Movers.ApplyAll()
        -- Last, over what each part's own layout set: the player's draw order.
        ns.Layers.Apply()
        if ns.Test then ns.Test.Reapply() end
        if pendingFx then
            pendingFx = false
            DUI.BarFx.Refresh()
        end
    end, "unitframes:refresh")
end

local function updateAll()
    for _, f in pairs(ns.frames) do UF.UpdateAll(f, true) end
end

-- Range and mouseover have no change events, so one shared ticker checks the
-- frames that fade (by range, or out of combat).
local rangeTicker
local function startRangeTicker()
    if rangeTicker then return end
    rangeTicker = CreateFrame("Frame")
    local elapsed = 0
    rangeTicker:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < UF.RANGE_INTERVAL then return end
        elapsed = 0
        for _, spec in ipairs(ns.SPECS) do
            local f = ns.frames[spec.unit]
            if f and spec.range and f:IsShown() then UF.UpdateRange(f) end
        end
        ns.Stacks.EachShown(UF.UpdateRange)
        local companions = DUI.IS_RETAIL and not IsInRaid()
        for _, b in ns.Group.Buttons() do
            if b:IsShown() then
                UF.UpdateRange(b)
                ns.GroupParts.UpdateBuffsSeen(b)
                ns.TileInfo.Tick(b)
                if companions then UF.ReadCompanion(b) end
            end
        end
    end)
end
ns.RangeTicker = function() return rangeTicker end

-- A unit token shown by one of the frames or group buttons. The client sends a
-- unit event once per token, so "target" arrives on its own.
local OWN_UNITS = { player = true, pet = true, target = true, focus = true, targettarget = true, focustarget = true, pettarget = true }
function ns.OurUnit(unit)
    if type(unit) ~= "string" or isSecret(unit) then return false end
    return OWN_UNITS[unit] == true or unit:find("^party%d") ~= nil or unit:find("^arena%d") ~= nil or unit:find("^boss%d") ~= nil or unit:find("^raid%d") ~= nil
end

-- Who is on a unit token, as a plain string to compare with last time: the
-- GUID, else name and realm (a GUID is secret in a battleground, a name isn't).
-- nil when neither can be read.
local function plain(v) return type(v) == "string" and not isSecret(v) end
function ns.WhoOn(unit)
    local guid = UnitGUID(unit)
    if plain(guid) then return guid end
    local name, realm = UnitName(unit)
    if not plain(name) then return nil end
    if type(realm) ~= "nil" and not plain(realm) then return nil end
    return name .. "-" .. (type(realm) == "nil" and "" or realm)
end

-- Event bursts collected into one pass on the next frame (the queued fns).
local queued, pending = {}, false
local function flush()
    pending = false
    for fn in pairs(queued) do
        queued[fn] = nil
        DUI.SafeCall(fn)
    end
end
local function later(fn)
    queued[fn] = true
    if pending then return end
    pending = true
    C_Timer.After(0, flush)
end

-- The API's notice that a single frame has a new occupant (its unit token
-- stays the same, empty or not).
local function occupant(unit)
    local f = ns.frames[unit]
    if not f then return end
    -- A hit or heal still playing on the bar was the last occupant's.
    if f.health then DUI.BarFx.ClearReaction(f.health) end
    DUI.APIReport.Occupant("unit", f, unit)
end

local function registerEvents()
    startRangeTicker()
    UF.ResolveRangeSpell()
    DUI.RegisterEvent("SPELLS_CHANGED", UF.ResolveRangeSpell)
    DUI.RegisterEvent("PLAYER_ENTERING_WORLD", updateAll)
    -- Total RP 3 learned a roleplay name (DUI.UnitName), so each shown frame
    -- and tile with a unit redraws its name.
    DUI.On("NamesChanged", function()
        local function one(f)
            f.paintedWho = nil
            if f:IsShown() and type(f.unitToken) == "string" and UnitExists(f.unitToken) then UF.UpdateIdentity(f) end
        end
        for _, f in pairs(ns.frames) do one(f) end
        for _, b in ipairs(ns.Party.group.buttons) do one(b) end
        for _, b in ipairs(ns.Raid.buttons) do one(b) end
        for _, b in ipairs(ns.RaidPets.buttons) do one(b) end
        ns.Stacks.Each(one)
    end)
    -- The client redrew its portrait images, and a face drawn before can now
    -- show someone else (your own, the focus's), or be the blank one handed
    -- out before a new unit's art was ready. The game's own frames draw every
    -- portrait again on this event, so every shown frame and tile does too.
    DUI.RegisterEvent("PORTRAITS_UPDATED", function() ns.RedrawPortraits() end)
    DUI.RegisterEvent("PLAYER_TARGET_CHANGED", function()
        UF.UpdateAll(ns.frames.target, true)
        UF.UpdateAll(ns.frames.targettarget, true)
        UF.NotePaint(ns.frames.target)
        UF.NotePaint(ns.frames.targettarget)
        occupant("target")
        occupant("targettarget")
        CB.Refresh(ns.targetCastbar)
        CB.Refresh(ns.targetCastbarFree)
        Auras.Refresh(ns.auras)
        ns.Combo.Update(ns.combo, true)
        ns.GroupParts.UpdateTargetMarks()
    end)
    -- Your DoTs on the target changed (a cast, a tick, one expired). key is the
    -- one mob that changed (Dots.KeyOf), nil for any number of them. A tick on
    -- another mob (every nameplate's) leaves the frame alone.
    DUI.On("DotsChanged", function(key)
        local f = ns.frames.target
        if not (f and f:IsShown()) then
            if f then f.paintedWho = nil end
            return
        end
        if key ~= nil and key ~= DUI.Dots.KeyOf("target") then return end
        UF.UpdateDots(f)
    end)
    DUI.RegisterEvent("PLAYER_FOCUS_CHANGED", function()
        UF.UpdateAll(ns.frames.focus, true)
        UF.UpdateAll(ns.frames.focustarget, true)
        occupant("focus")
        occupant("focustarget")
        CB.Refresh(ns.focusCastbar)
        CB.Refresh(ns.focusCastbarFree)
        Auras.Refresh(ns.focusAuras)
    end)
    DUI.RegisterEvent("UNIT_PET", function(_, unit)
        if unit == "player" then
            UF.UpdateAll(ns.frames.pet, true); occupant("pet")
            UF.UpdateAll(ns.frames.pettarget, true); occupant("pettarget")
            Auras.Refresh(ns.petAuras)
        end
    end)
    DUI.RegisterEvent("UNIT_TARGET", function(_, unit)
        if unit == "target" then UF.UpdateAll(ns.frames.targettarget, true); occupant("targettarget") end
        if unit == "focus" then UF.UpdateAll(ns.frames.focustarget, true); occupant("focustarget") end
        if unit == "pet" then UF.UpdateAll(ns.frames.pettarget, true); occupant("pettarget") end
    end)
    for _, e in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
        DUI.RegisterEvent(e, function()
            UF.UpdateAll(ns.frames.player)
            UF.UpdateAll(ns.frames.target)
        end)
    end
    -- Threat changes arrive for you or for the mob, so re-read both. In a raid
    -- they come for every mob and member many times a second, so they're
    -- batched into one pass on the next frame. A tile only reads its own
    -- member's state, which changes with UNIT_THREAT_SITUATION_UPDATE for that
    -- member, so only those tiles are redone (a mob's list update, many per
    -- second, only touches target and focus). Your own change, or combat
    -- ending, redoes every tile.
    local tilesDue, allDue = {}, false
    local function threat()
        UF.UpdateThreat(ns.frames.target)
        UF.UpdateThreat(ns.frames.focus)
        ns.Stacks.EachShown(UF.UpdateThreat)
        if not (allDue or next(tilesDue)) then return end
        for _, b in ns.Group.Buttons() do
            if allDue or tilesDue[b.unitToken] then UF.UpdateThreat(b) end
        end
        wipe(tilesDue)
        allDue = false
    end
    DUI.RegisterEvent("UNIT_THREAT_SITUATION_UPDATE", function(_, unit)
        if type(unit) ~= "string" or isSecret(unit) or unit == "player" then
            allDue = true
        else
            tilesDue[unit] = true
        end
        later(threat)
    end)
    DUI.RegisterEvent("UNIT_THREAT_LIST_UPDATE", function() later(threat) end)
    DUI.RegisterEvent("PLAYER_REGEN_ENABLED", function() allDue = true; later(threat) end)
    UF.fighting = InCombatLockdown() and true or false
    for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        DUI.RegisterEvent(e, function()
            UF.fighting = e == "PLAYER_REGEN_DISABLED"
            for _, f in pairs(ns.frames) do f.paintedWho = nil end   -- a crown can hide in a fight
            UF.UpdateCombat(ns.frames.player)
            -- The combat icon: at once when a fight starts, easing out (and the
            -- Zzz back in) when it ends. Test mode keeps its sample.
            local me = ns.frames.player
            if not me.test then UF.UpdateStatus(me, nil, not UF.fighting) end
            ns.Moments.Fight(UF.fighting)
            -- Tile icons set to hide in combat.
            for _, b in ns.Group.Buttons() do
                UF.UpdateLeader(b, nil, true)
                UF.UpdateRole(b)
            end
        end)
    end
    -- Leader, resting and your own level have no unit events of their own. A
    -- member's faction update only redoes their tile, like the threat pass.
    local statusDue, statusAll = {}, false
    local function status()
        for _, f in pairs(ns.frames) do
            if not f.test then UF.UpdateStatus(f, nil, true) end
        end
        ns.Stacks.EachShown(function(b) if not b.test then UF.UpdateStatus(b, nil, true) end end)
        if statusAll or next(statusDue) then
            for _, b in ns.Group.Buttons() do
                if statusAll or statusDue[b.unitToken] then
                    UF.UpdateStatus(b, nil, true)   -- the tab's crown, PvP flag and level
                    UF.UpdateLeader(b, nil, true)   -- the corner crown
                end
            end
        end
        wipe(statusDue)
        statusAll = false
    end
    for _, e in ipairs({ "PLAYER_UPDATE_RESTING", "PARTY_LEADER_CHANGED", "PLAYER_LEVEL_UP" }) do
        DUI.RegisterEvent(e, function() statusAll = true; later(status) end)
    end
    -- PvP flag changes arrive as a faction update for every unit the client
    -- knows (every nameplate too, many per second in a battleground), so only
    -- the frames' own units start a pass.
    DUI.RegisterEvent("UNIT_FACTION", function(_, unit)
        if not ns.OurUnit(unit) then return end
        if unit == "player" then
            statusAll = true
        else
            statusDue[unit] = true
        end
        later(status)
    end)
    -- Your PvP flag's countdown started, stopped or was reset.
    DUI.RegisterEvent("PVP_TIMER_UPDATE", function() UF.UpdatePvPTimer(ns.frames.player) end)
    -- Role icons: someone picked a role, or the roster changed who's there.
    local function roles()
        for _, f in pairs(ns.frames) do
            if not f.test then UF.UpdateRole(f) end
        end
        for _, b in ns.Group.Buttons() do UF.UpdateRole(b) end
    end
    DUI.RegisterEvent("PLAYER_ROLES_ASSIGNED", function() later(roles) end)
    -- Ready checks: each tile's answer (UF.UpdateReady). A raid's answers arrive
    -- one by one, batched into one pass on the next frame. They stay READY_HOLD
    -- seconds after the check ends, and a new check restarts the clock.
    local function ready()
        for _, b in ns.Group.Buttons() do UF.UpdateReady(b) end
    end
    DUI.RegisterEvent("READY_CHECK", function()
        UF.readyCheck = "running"
        UF.readyRound = (UF.readyRound or 0) + 1
        ready()
    end)
    DUI.RegisterEvent("READY_CHECK_CONFIRM", function() later(ready) end)
    DUI.RegisterEvent("READY_CHECK_FINISHED", function()
        UF.readyCheck = "finished"
        -- Everyone ready: the ripple lights every tile, so an answer landing
        -- now gets no light of its own (it would restart the ripple).
        local all = ns.Moments.EveryoneReady()
        UF.readyRipple = all
        ready()
        UF.readyRipple = nil
        if all then ns.Moments.AllReady() end
        local round = UF.readyRound
        C_Timer.After(UF.READY_HOLD, function()
            if UF.readyRound ~= round then return end
            UF.readyCheck = nil
            ready()
        end)
    end)
    -- A summon on its way, answered or gone (UF.UpdateSummon). Batched, so a
    -- warlock's ritual reaching several tiles at once is one pass.
    local function summons()
        for _, b in ns.Group.Buttons() do UF.UpdateSummon(b) end
    end
    DUI.RegisterEvent("INCOMING_SUMMON_CHANGED", function() later(summons) end)
    -- A rez cast on a member starting or stopping (UF.UpdateRez), batched too.
    local function rezzes()
        for _, b in ns.Group.Buttons() do UF.UpdateRez(b) end
    end
    DUI.RegisterEvent("INCOMING_RESURRECT_CHANGED", function() later(rezzes) end)
    -- A roster change can put someone new on a button that keeps its unit token
    -- ("party2"), so the header never re-sends it. Re-read them all, batched
    -- into one pass on the next frame since a filling raid sends dozens at
    -- once. A button whose player is unchanged (most of them on every pass in a
    -- battleground or a filling raid) only reads what a roster change can
    -- affect: online, crown, role. A changed unit token already redid
    -- everything (Group.lua's OnAttributeChanged, which keeps rosterWho).
    -- Someone new on the same token gets everything, including the target
    -- outline and their pet's button (the pet token stays, but its owner's
    -- class and pet are new). Its unit events are registered again too, as for
    -- a new token: in a battleground, where someone leaving moves everyone after
    -- them up a raid slot, tiles kept missing the incoming heals of the player
    -- who moved onto their token, and a sort change (which hands every tile a
    -- new token, so registers it again) brought them back.
    local function redrawTile(b)
        UF.RegisterUnitEvents(b)
        ns.GroupParts.PointAuras(b)
        UF.UpdateAll(b, true)   -- status, crown and role included
        ns.GroupParts.UpdateTargetMark(b)
        if b.pet then
            UF.RegisterUnitEvents(b.pet)
            ns.PartyPets.Refresh(b.pet)
        end
        if b.ptarget then ns.PartyTargets.Refresh(b.ptarget) end
    end
    UF.RedrawTile = redrawTile
    local function roster()
        for _, f in pairs(ns.frames) do
            if not f.test then
                UF.UpdateStatus(f)
                UF.UpdateRole(f)
            end
            ns.Texts.Update(f, "roster")   -- a group part (moved to another group)
        end
        for _, b in ns.Group.Buttons() do
            ns.Texts.Update(b, "roster")
            local who = UnitExists(b.unitToken) and ns.WhoOn(b.unitToken) or nil
            if who and who == b.rosterWho then
                UF.UpdateStatus(b)
                UF.UpdateLeader(b)
                UF.UpdateRole(b)
            elseif UnitExists(b.unitToken) then
                b.rosterWho = who
                redrawTile(b)
            else
                b.rosterWho = nil
                ns.GroupParts.PointAuras(b)
                UF.UpdateStatus(b)
                UF.UpdateLeader(b)
                UF.UpdateRole(b)
                ns.GroupParts.UpdateTargetMark(b)
                if b.pet then ns.PartyPets.Refresh(b.pet) end
                if b.ptarget then ns.PartyTargets.Refresh(b.ptarget) end
            end
        end
    end
    -- Float: someone joining brings the tiles back. Only on a rise, since
    -- leaving or a reshuffle fires this too. Applies to both party and raid.
    local members = GetNumGroupMembers()
    DUI.RegisterEvent("GROUP_ROSTER_UPDATE", function()
        UF.rosterGen = UF.rosterGen + 1   -- invalidates the range check's cached answers (UF.UpdateRange)
        local now = GetNumGroupMembers()
        if now > members then
            DUI.Fade.Wake("UnitFrames.party")
            DUI.Fade.Wake("UnitFrames.raid")
        end
        members = now
        later(roster)
    end)
    -- After a loading screen the game's own group frames redraw in full
    -- (CompactUnitFrame on PLAYER_ENTERING_WORLD): what changed while you were
    -- loading, and members the client only learned about once you were in (a
    -- battleground filling, a party zoning in after you), send no event of
    -- their own, so a tile kept what it drew before. Each tile is drawn again,
    -- its unit events registered anew.
    local function enteredWorld()
        for _, b in ns.Group.Buttons() do
            if not b.test and type(b.unitToken) == "string" and UnitExists(b.unitToken) then
                b.rosterWho = ns.WhoOn(b.unitToken)
                redrawTile(b)
            end
        end
    end
    DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function() later(enteredWorld) end)
    -- Marking several mobs in a row (a marking macro) sends a burst of these,
    -- each one asking every frame and tile: one pass on the next frame.
    local function markers()
        for _, f in pairs(ns.frames) do UF.UpdateMarker(f, true) end
        ns.Stacks.EachShown(function(b) UF.UpdateMarker(b, true) end)
        for _, b in ns.Group.Buttons() do UF.UpdateMarker(b, true) end
    end
    DUI.RegisterEvent("RAID_TARGET_UPDATE", function() later(markers) end)
end

-- Pieces out on their own that can follow a fade of their own instead of
-- their frame's: the frame's field holding the piece, the field saying it's
-- out, and its settings (<unit>.<kind>OwnFade, <unit>.<kind>Fade).
ns.OWN_FADE = {
    portrait = { holder = "portraitHolder", out = "portraitFree" },
    power = { holder = "freePower", out = "powerFree" },
}
ns.OWN_FADE_ORDER = { "portrait", "power" }

-- Whether the piece's own switch ("has its own fade") is on. Read from the
-- saved table: the fade asks every tick.
local function ownSwitch(f, kind)
    local db = ns.module and ns.module.db
    local cfg = db and db[f.spec.unit]
    return type(cfg) == "table" and cfg[kind .. "OwnFade"] == true
end

-- Whether frame f's piece (a kind above) is out of its frame's fade.
function ns.OwnFade(f, kind)
    if not f[ns.OWN_FADE[kind].out] then return false end
    if ownSwitch(f, kind) then return true end
    -- In a fade group it fades with the group, its own switch on or off.
    return DUI.Fade.GroupOf("UnitFrames", f.spec.unit .. "." .. kind .. "Fade") ~= nil
end

function ns.PortraitOwnFade(f) return ns.OwnFade(f, "portrait") end

-- Whether piece p of frame f has left the frame's fade for its own.
function ns.FadesAlone(f, p)
    if p.resourceRow then return ns.Resources.FadesAlone(p.resourceRow) end
    for _, kind in ipairs(ns.OWN_FADE_ORDER) do
        if p == f[ns.OWN_FADE[kind].holder] and ns.OwnFade(f, kind) then return true end
    end
    return false
end

-- A piece just moved between its frame's fade and its own: both areas paint
-- at once, so it doesn't keep the alpha the other one gave it.
function ns.PlaceOwnFades(f)
    f.ownFade = f.ownFade or {}
    for _, kind in ipairs(ns.OWN_FADE_ORDER) do
        if f[ns.OWN_FADE[kind].holder] then
            local own = ns.OwnFade(f, kind)
            local make = f.ownFadeArea and f.ownFadeArea[kind]
            if own and make then
                f.ownFadeArea[kind] = nil
                make()
            end
            local was = f.ownFade[kind]
            if was ~= own then
                f.ownFade[kind] = own
                -- The first layout: the areas paint by themselves.
                if was ~= nil then
                    DUI.Fade.Repaint("UnitFrames." .. f.spec.unit)
                    DUI.Fade.Repaint("UnitFrames." .. kind .. "." .. f.spec.unit)
                end
            end
        end
    end
end

-- A piece put in a fade group or taken out of one changes areas too.
DUI.On("SettingChanged", function(scope, path)
    if scope ~= "general" or path ~= "fadeGroups" or not ns.frames then return end
    for _, unit in ipairs({ "player", "target", "focus" }) do
        local f = ns.frames[unit]
        if f then ns.PlaceOwnFades(f) end
    end
end)

-- Units whose fade can wait for full health (the Fade card's "fullHealth").
ns.FADE_FULL_HEALTH = { player = true, pet = true }

-- Frames that can't float (Fade.Register's float = false). They already come
-- and go with their unit.
ns.FLOAT = { target = false, targettarget = false, focus = false, focustarget = false, pettarget = false, partyTarget = false }

-- Frames that only exist while you have a target, so the fade's Show with a
-- target would just mean always shown.
ns.WITH_TARGET = { target = true, targettarget = true }

-- Health is secret, so whether it's full is left to the game at paint time
-- (UF.FullHealthAlpha). A change counts as activity instead: the frame comes
-- back and fades again a delay after the last change (a heal back to full).
ns.healthAt = {}
local healthWatch = CreateFrame("Frame")
healthWatch:SetScript("OnEvent", function(_, _, unit) ns.healthAt[ns.Vehicle.FrameOf(unit)] = GetTime() end)

-- In a vehicle the two frames show the vehicle and you (Vehicle.lua).
function ns.WatchHealth(riding)
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH" }) do
        healthWatch:UnregisterEvent(e)
        healthWatch:RegisterUnitEvent(e, "player", riding and "vehicle" or "pet")
    end
end
ns.WatchHealth(false)

ns.HEALTH_WAKE = 0.3   -- seconds a change keeps waking it (a few fade ticks)

function ns.HealthWake(unit)
    local t = ns.healthAt[unit]
    if t == nil or GetTime() - t > ns.HEALTH_WAKE then return false end
    return DUI:Get("UnitFrames", unit .. ".fade.fullHealth") == true
end

-- Units whose fade can wait for full mana (the Fade card's "fullMana").
ns.FADE_FULL_MANA = { player = true }

-- Mana is plain out of a fight, so there it's simply read on each change and
-- the frame stays shown while it's short. In a fight (or under the client's
-- restrictions) it reads secret: then whether it's full is left to the game at
-- paint time (UF.FullManaAlpha) and a change counts as activity, as health
-- does. The events are only on while the switch is.
ns.manaShort, ns.manaAt = {}, {}   -- short: true, false, or nil while secret
local manaWatch = CreateFrame("Frame")

local function readMana(unit)
    if not UF.ShowsMana(unit) then return false end
    local cur, max = UnitPower(unit, UF.MANA), UnitPowerMax(unit, UF.MANA)
    if isSecret(cur) or isSecret(max) or type(cur) ~= "number" or type(max) ~= "number" then return nil end
    return cur < max
end

manaWatch:SetScript("OnEvent", function(_, event, unit, kind)
    unit = event == "PLAYER_REGEN_ENABLED" and "player" or unit
    if isSecret(kind) or (kind ~= nil and kind ~= "MANA") then return end
    ns.manaShort[unit] = readMana(unit)
    ns.manaAt[unit] = GetTime()
end)

function ns.WatchMana(db)
    local fade = db.player and db.player.fade
    local on = type(fade) == "table" and fade.fullMana == true
    if on == (manaWatch.on or false) then return end
    manaWatch.on = on
    if on then
        manaWatch:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
        manaWatch:RegisterUnitEvent("UNIT_MAXPOWER", "player")
        manaWatch:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
        manaWatch:RegisterEvent("PLAYER_REGEN_ENABLED")   -- plain again: read it
        ns.manaShort.player = readMana("player")
    else
        manaWatch:UnregisterAllEvents()
        ns.manaShort.player = nil
    end
end

-- With full health on too and mana secret, the health curve sets the alpha
-- and mana can only be judged by its changes: mana that is short keeps
-- changing (spending, then regen ticks a few seconds apart), full mana goes
-- quiet. So a change keeps the frame shown this long.
ns.MANA_QUIET = 7

function ns.ManaWake(unit)
    if DUI:Get("UnitFrames", unit .. ".fade.fullMana") ~= true then return false end
    if ns.manaShort[unit] == true then return true end
    local t = ns.manaAt[unit]
    if t == nil or not UF.ShowsMana(unit) then return false end
    local wait = ns.HEALTH_WAKE
    if ns.manaShort[unit] == nil and DUI:Get("UnitFrames", unit .. ".fade.fullHealth") == true then
        wait = ns.MANA_QUIET
    end
    return GetTime() - t <= wait
end

-- The wake for a unit's fade entry: a health or mana change, or mana short.
function ns.FadeWake(unit)
    local health, mana = ns.FADE_FULL_HEALTH[unit], ns.FADE_FULL_MANA[unit]
    if not (health or mana) then return nil end
    return function()
        return (health and ns.HealthWake(unit)) or (mana and ns.ManaWake(unit)) or false
    end
end

-- "Fade when empty" and "Fade when full" (<unit>.powerFade.empty / .full): a
-- power bar on its own, with its own fade, fades while its power sits at an
-- end, whatever Visible says, its delay after it got there. Out of a fight the
-- power is plain and read each fade tick. In a fight (and under the client's
-- restrictions) it reads secret and can't be compared: the bar may fade once
-- its power events have been quiet for the delay, and at paint time the game
-- decides through a curve whether the power is at an end (UF.PowerEndsAlpha),
-- so a bar resting halfway stays shown.
ns.powerEnds = {}   -- unit -> { since, at, goal, on, secret, empty, full }
local endsWatch = {}

local function endsState(unit)
    local s = ns.powerEnds[unit]
    if not s then
        s = {}
        ns.powerEnds[unit] = s
    end
    return s
end

-- Power events only while a switch is on and the bar fades by its own rules.
local function watchEnds(unit, on)
    local w = endsWatch[unit]
    if ((w and w.on) or false) == on then return end
    if not w then
        w = CreateFrame("Frame")
        w:SetScript("OnEvent", function(_, event, _, kind)
            local s = endsState(unit)
            if event == "UNIT_POWER_FREQUENT" then
                -- A druid's mana ticking under her energy isn't the bar's power.
                if not isSecret(kind) and kind ~= nil then
                    local _, token = UnitPowerType(unit)
                    if not isSecret(token) and token ~= nil and token ~= kind then return end
                end
            else
                s.since = nil   -- another power or another unit: wait again
            end
            s.at = GetTime()
        end)
        endsWatch[unit] = w
    end
    w.on = on
    if on then
        w:RegisterUnitEvent("UNIT_POWER_FREQUENT", unit)
        w:RegisterUnitEvent("UNIT_DISPLAYPOWER", unit)
        if unit == "target" then w:RegisterEvent("PLAYER_TARGET_CHANGED") end
        if unit == "focus" then w:RegisterEvent("PLAYER_FOCUS_CHANGED") end
    else
        w:UnregisterAllEvents()
        ns.powerEnds[unit] = nil
    end
end

-- The cap for frame f's power bar area: its faded opacity while the power
-- rests at an end, else nothing. goal is where the area's own rules put it.
function ns.PowerEndsCap(f, unit)
    local path = unit .. ".powerFade"
    local area = { key = "UnitFrames.power." .. unit, scope = "UnitFrames", path = path }
    return function(goal)
        local t = DUI:Get("UnitFrames", path)
        local empty = type(t) == "table" and t.empty == true
        local full = type(t) == "table" and t.full == true
        -- In a fade group with its own switch off, the bar follows the group
        -- alone: the options gray these two out then.
        local on = (empty or full) and not f.test and f.powerFree == true and ownSwitch(f, "power")
        watchEnds(unit, on)
        if not on then return nil end
        local s = endsState(unit)
        s.goal, s.on, s.empty, s.full = goal, false, empty, full
        local _, alpha, _, delay = DUI.Fade.Read(area)
        local now = GetTime()
        local v, max = UnitPower(unit), UnitPowerMax(unit)
        local quiet
        if type(v) == "number" and type(max) == "number" and not isSecret(v) and not isSecret(max) then
            s.secret = false
            if not ((empty and v <= 0) or (full and max > 0 and v >= max)) then
                s.since = nil
                return nil
            end
            s.since = s.since or now
            quiet = now - s.since >= delay
        else
            s.secret, s.since = true, nil
            quiet = now - (s.at or 0) >= delay
        end
        if not quiet then return nil end
        s.on = true
        return alpha
    end
end

-- Each standalone power bar's unlock handle: its name and first spot. The
-- target's and focus's start just under their frame, clear of a cast bar there.
local POWER_MOVERS = {
    player = { "Player Power Bar", { "BOTTOM", nil, "BOTTOM", 0, 215 } },
    target = { "Target Power Bar", { "TOP", "DaylightUIFrame_target", "BOTTOM", 0, -14 } },
    focus = { "Focus Power Bar", { "TOP", "DaylightUIFrame_focus", "BOTTOM", 0, -14 } },
}
-- Each portrait's own handle, first beside its frame's outer end.
local PORTRAIT_MOVERS = {
    player = { "Player Portrait", { "RIGHT", "DaylightUIFrame_player", "LEFT", -12, 0 } },
    target = { "Target Portrait", { "LEFT", "DaylightUIFrame_target", "RIGHT", 12, 0 } },
    focus = { "Focus Portrait", { "LEFT", "DaylightUIFrame_focus", "RIGHT", 12, 0 } },
}

-- A frame or power bar resized in unlock mode takes the cast bar and swing
-- timer attached to it along right away.
local function sizeWithHung(f)
    return { scale = function(s)
        if f:GetScale() ~= s then f:SetScale(s) end
        for _, h in ipairs({ ns.playerCastbar or false, ns.targetCastbarFree or false, ns.focusCastbarFree or false, ns.swing or false }) do
            if h and h.scaleKey == f.moverKey then CB.PutScale(h) end
        end
    end }
end

function ns.Build(mod)
    ns.module = mod
    DUI.SafeCall(ns.AuraGroups.TakePlugins)
    DUI.SafeCall(ns.TakePluginStyles)
    ns.MigrateText(mod.db)
    ns.MigrateRaidText(mod.db)
    -- A failed upgrade is reported, but the frames still get built.
    DUI.SafeCall(ns.UpgradeGroupFrames, DUI.DB.Active())
    DUI.AfterCombat(function()
        for _, spec in ipairs(ns.SPECS) do
            local f = UF.Create(spec)
            ns.frames[spec.unit] = f
            UF.Wire(f)
            ns.Moments.Prepare(f)
            DUI.APIReport.Made("unit", f, spec.unit, false)
            if spec.poll then UF.EnablePolling(f, spec.poll) end
            f.moverKey = "unitframes." .. spec.unit
            DUI.Movers.Register(f, f.moverKey, spec.label, spec.default, sizeWithHung(f))
            local list = { f }   -- requested ten times a second, so reuse one table
            f.pieces = list      -- and these share the frame's strata (ns.ApplyStrata)
            if ns.PowerBar.FREE[spec.unit] and f.power then
                -- Its standalone power bar, when used (fades with the frame).
                list[2] = ns.PowerBar.Create(f)
                DUI.Movers.Register(list[2], ns.PowerBar.KeyFor(spec.unit), POWER_MOVERS[spec.unit][1], POWER_MOVERS[spec.unit][2],
                    sizeWithHung(list[2]))
            end
            if spec.unit == "player" then
                -- The druid form bars (fade with the frame; their own handle once moved).
                list[#list + 1] = ns.DruidBars.Create(f)
                DUI.Movers.Register(ns.DruidBars.Holder(), ns.DruidBars.KEY, "Druid Form Bars", ns.DruidBars.HOME)
                DUI.Movers.Suspend(ns.DruidBars.KEY, true)
            end
            if f.threatTag then
                -- Its standalone threat % tag, when used (fades with the frame).
                list[#list + 1] = UF.CreateThreatHolder(f)
                DUI.Movers.Register(f.threatHolder, UF.THREAT_KEY, "Target Threat %", { "CENTER", nil, "CENTER", 0, 120 })
            end
            if f.portrait and UF.PORTRAIT_FREE[spec.unit] then
                -- Its portrait on its own, when used (fades with the frame).
                list[#list + 1] = UF.CreatePortraitHolder(f)
                local m = PORTRAIT_MOVERS[spec.unit]
                DUI.Movers.Register(f.portraitHolder, UF.PORTRAIT_FREE[spec.unit], m[1], m[2])
                -- The click over it follows the holder wherever it's put.
                DUI.On("MoverApplied", function(key)
                    if key == UF.PORTRAIT_FREE[spec.unit] then UF.PlacePortraitClick(f) end
                end)
            end
            -- The pieces fade by the frame's own rules (its full health or mana wait).
            for i = 2, #list do list[i].fadeOf = f end
            -- A portrait or power bar on its own with a fade of its own leaves
            -- the frame's list for its own area (the lists are kept and refilled).
            local without = {}
            local function frameList()
                local alone = false
                for i = 2, #list do
                    if ns.FadesAlone(f, list[i]) then alone = true; break end
                end
                if not alone then return list end
                local n = 0
                for i = 1, #list do
                    if i == 1 or not ns.FadesAlone(f, list[i]) then n = n + 1; without[n] = list[i] end
                end
                for i = #without, n + 1, -1 do without[i] = nil end
                return without
            end
            DUI.Fade.Register{ key = "UnitFrames." .. spec.unit, scope = "UnitFrames", path = spec.unit .. ".fade",
                page = "UnitFrames." .. spec.unit, frames = frameList, paint = UF.PaintFade, whole = true,
                float = ns.FLOAT[spec.unit],
                wake = ns.FadeWake(spec.unit) }
            -- Each piece's own area is made the first time it's wanted
            -- (ns.PlaceOwnFades), so players who never use it pay nothing a tick.
            f.ownFadeArea = {}
            for kind, info in pairs(ns.OWN_FADE) do
                local h = f[info.holder]
                if h then
                    local mine = {}
                    f.ownFadeArea[kind] = function()
                        DUI.Fade.Register{ key = "UnitFrames." .. kind .. "." .. spec.unit, scope = "UnitFrames",
                            path = spec.unit .. "." .. kind .. "Fade",
                            cap = kind == "power" and ns.PowerEndsCap(f, spec.unit) or nil,
                            page = "UnitFrames." .. spec.unit, paint = UF.PaintFade, whole = true, float = false,
                            frames = function()
                                mine[1] = ns.OwnFade(f, kind) and h or nil
                                return mine
                            end }
                    end
                end
            end
        end
        -- The target's cast bar covers its power bar and follows the angled end.
        local target = ns.frames.target
        ns.targetCastbar = CB.Create("target", target, target.power)
        -- The focus's the same way, in its power bar.
        local focus = ns.frames.focus
        ns.focusCastbar = CB.Create("focus", focus, focus.power)
        ns.focusCastbarFree = CB.Create("focus")
        ns.focusCastbarFree.near = focus
        ns.focusCastbarFree.under, ns.focusCastbarFree.hangAt = focus, "slide"
        ns.focusCastbarFree.moverKey = "unitframes.focusCastbar"
        ns.FadeWith(focus, ns.focusCastbar, ns.focusCastbarFree)
        DUI.Movers.Register(ns.focusCastbarFree, "unitframes.focusCastbar", "Focus Cast Bar",
            { "TOP", "DaylightUIFrame_focus", "BOTTOM", 0, -40 }, { scale = function() CB.PutScale(ns.focusCastbarFree) end })
        -- Or a bar of its own, when it's detached.
        ns.targetCastbarFree = CB.Create("target")
        ns.targetCastbarFree.near = target
        ns.targetCastbarFree.under, ns.targetCastbarFree.hangAt = target, "slide"
        -- Under the frame it only clears the combo pips while they show.
        ns.targetCastbarFree.pips = DUI.Motion.Slider(function() CB.PlacePips(ns.targetCastbarFree) end,
            { parent = ns.targetCastbarFree, dur = DUI.Motion.FAST, p = 0 })
        ns.targetCastbarFree.moverKey = "unitframes.targetCastbar"
        DUI.Movers.Register(ns.targetCastbarFree, "unitframes.targetCastbar", "Target Cast Bar",
            { "TOP", "DaylightUIFrame_target", "BOTTOM", 0, -40 }, { scale = function() CB.PutScale(ns.targetCastbarFree) end })
        ns.playerCastbar = CB.Create("player")
        -- It hangs under the player frame unless detached in the options.
        ns.playerCastbar.under = ns.frames.player
        ns.playerCastbar.near = ns.frames.player
        ns.playerCastbar.moverKey = "unitframes.playerCastbar"
        -- Under the frame it hangs past the druid form bars while they show.
        ns.playerCastbar.roomOf = ns.DruidBars.Room
        ns.playerCastbar.pips = DUI.Motion.Slider(function() CB.PlacePips(ns.playerCastbar) end,
            { parent = ns.playerCastbar, dur = DUI.Motion.FAST, p = 0 })
        ns.DruidBars.onRoom = function(room)
            local h = ns.playerCastbar
            -- Only the cast bar moves for a different number of rows. Laying every frame
            -- out again here made each shift stutter.
            if room > 0 and h.room ~= room then
                h.room = room
                CB.PlacePips(h)
            end
            CB.PipsUp(h, room > 0)
        end
        DUI.Movers.Register(ns.playerCastbar, "unitframes.playerCastbar", "Player Cast Bar", { "BOTTOM", nil, "BOTTOM", 0, 180 },
            { scale = function() CB.PutScale(ns.playerCastbar) end })
        -- Its own fade. The key stays out of the unit frames' hushes, so a craft
        -- at a campfire still shows its cast.
        local castList = { ns.playerCastbar }
        DUI.Fade.Register{ key = "PlayerCastbar", scope = "UnitFrames", path = "playerCastbar.fade", page = "UnitFrames.player",
            frames = function() return castList end, paint = CB.PaintFade, float = false }
        ns.HealerMana.Create()
        -- The swing timers hang under the cast bar unless detached.
        ns.swing = ns.Swing.Create()
        if ns.swing then
            DUI.Movers.Register(ns.swing, "unitframes.swing", "Swing Timer", { "BOTTOM", nil, "BOTTOM", 0, 150 },
                { scale = function() CB.PutScale(ns.swing) end })
            -- Each detached bar gets its own handle, just under the group's spot.
            local own = { { "main", "Main Hand Swing Timer", 124 }, { "off", "Off Hand Swing Timer", 100 },
                          { "ranged", "Ranged Swing Timer", 76 } }
            for _, o in ipairs(own) do
                DUI.Movers.Register(ns.swing.pods[o[1]], ns.Swing.MOVERS[o[1]], o[2], { "BOTTOM", nil, "BOTTOM", 0, o[3] })
                DUI.Movers.Suspend(ns.Swing.MOVERS[o[1]], true)
            end
            -- Its own fade, and it leaves with the unit frames when they are
            -- hushed (sitting at a campfire). No "Only when something changes":
            -- its visibility setting already shows it only while you swing.
            local swing = ns.swing
            local parts = { swing, swing.pods.main, swing.pods.off, swing.pods.ranged }
            DUI.Fade.Register{ key = "UnitFrames.swing", scope = "UnitFrames", path = "swing.fade", page = "UnitFrames.swing",
                frames = function() return parts end, paint = ns.Swing.PaintFade, float = false }
        end
        -- Enemy flag carriers in a battleground (Arena.lua).
        ns.Arena.Create()
        ns.Boss.Create()
        ns.Vehicle.Create()
        -- Your bars at your feet (Personal.lua).
        ns.Personal.Create()
        -- The raid: a header of buttons in a plain holder that carries the mover.
        local raid = ns.Raid.Create()
        DUI.Movers.Register(raid, "unitframes.raid", "Raid", { "TOPLEFT", nil, "TOPLEFT", 20, -220 })
        -- Raid 20 and Raid 40 can each have their own spot (Raid.lua).
        for n, spot in pairs(ns.Raid.CreateSpots()) do
            DUI.Movers.Register(spot, ns.Raid.SpotKey(n), n == 20 and "Raid 20" or "Raid 40", ns.Raid.SpotDefault,
                { scale = false, active = function() return ns.Raid.OwnSpot(n) end })
        end
        ns.Raid.CreatePreview()
        -- The raid's pets: beside the raid, or on a handle of their own (RaidPets.lua).
        local pets = ns.RaidPets.Create()
        DUI.Movers.Register(pets, ns.RaidPets.KEY, "Raid Pets", ns.RaidPets.Default, { scale = false })
        DUI.Movers.Suspend(ns.RaidPets.KEY, true)
        ns.RaidPets.group:CreatePreview()
        -- The party: a header of buttons in a plain holder that carries the
        -- mover. Its first frame starts where the first party frame always did
        -- (LEFT 70, 160, by its center).
        local party = ns.Party.Create()
        DUI.Movers.Register(party, "unitframes.party", "Party",
            { "TOPLEFT", nil, "LEFT", 70, ns.Party.DefaultY(mod.db.party) })
        ns.Party.CreatePreview()
        -- Party and raid: every tile in the group fades together, and hovering
        -- one wakes them all since you're about to click one.
        -- The raid's pet tiles fade with the raid.
        local raidTiles = {}
        local function withPets(list)
            for i = #raidTiles, 1, -1 do raidTiles[i] = nil end
            for _, b in ipairs(list) do raidTiles[#raidTiles + 1] = b end
            for _, b in ipairs(ns.RaidPets.buttons) do raidTiles[#raidTiles + 1] = b end
            return raidTiles
        end
        for _, g in ipairs(ns.Group.all) do
            if g.key == "party" or g.key == "raid" then
                local frames = function() return g.buttons end
                if g.key == "raid" then frames = function() return withPets(g.buttons) end end
                DUI.Fade.Register{ key = "UnitFrames." .. g.key, scope = "UnitFrames", path = g.key .. ".fade",
                    page = "UnitFrames." .. g.key, frames = frames, paint = UF.PaintFade, whole = true }
            end
        end
        ns.PartyTargets.RegisterFade()
        ns.auras = Auras.Create(ns.frames.target, "left", nil, mod.db.targetAuras)
        ns.FadeWith(ns.frames.target, ns.auras and ns.auras.debuffs, ns.auras and ns.auras.buffs,
                    ns.targetCastbar, ns.targetCastbarFree)
        ns.combo = ns.Combo.Create(ns.frames.target)
        if ns.combo then
            -- Its row on its own, when used (fades with the target frame).
            local holder = ns.Combo.CreateHolder(ns.combo)
            local pieces = ns.frames.target.pieces
            pieces[#pieces + 1] = holder
            holder.fadeOf = ns.frames.target
            DUI.Movers.Register(holder, ns.Combo.KEY, "Combo Points", ns.Combo.HOME)
        end
        ns.Resources.Build()
        ns.happiness = ns.Happiness.Create(ns.frames.pet)
        ns.RefitOnTab(ns.frames.target, function() return ns.auras end)
        registerEvents()
        ns.ClickCast.Start()
        ns.Layers.Hook()
        ns.Refresh(mod)
    end, "unitframes:build")
end
