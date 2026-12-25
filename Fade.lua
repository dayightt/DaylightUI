-- One fade engine for the whole UI. Every area that fades (a unit frame, a
-- bar, the buffs, the chat, the info panel, the tracker) registers here once,
-- and from then on only the engine sets its alpha. The same choices apply
-- everywhere (when to fade, to what opacity, back on mouseover, after what
-- delay), plus its own opacity while shown and one motion. Alpha only:
-- nothing is shown, hidden or moved, so protected frames are fine in combat.
--
-- Two parts: a ticker decides where each area should be, and a per-frame
-- driver eases it there, running only while something is moving. Each area's
-- alpha is tracked here in Lua and never read back with GetAlpha, so a secret
-- value or someone else's SetAlpha can't confuse it.
--
-- General's "Fade only in the open world" (fadeOpenWorldOnly) shows every
-- area in dungeons, raids, battlegrounds and arenas, updating on zone change.
-- Each card on the Fade page can set it for its own areas (fadeOpenWorldParts).
--
-- Float (an area's Visible pick "Only when something changes", mode "float"):
-- hidden out of combat, shown in combat, and shown briefly after a change it
-- reports (Fade.Wake: a buff gained or lost, a health change, quest
-- progress). General > Fade's "Float everything" picks it for every area at
-- once.
--
-- Fade groups (General > Fade, general.fadeGroups): areas in a group read the
-- group's settings instead of their own, and whatever brings one member back
-- (the mouse, a target, a change, Fade.Show) brings back the whole group.

local _, DUI = ...

local Fade = {}
DUI.Fade = Fade

Fade.TICK = 0.1 -- how often goals are checked
Fade.OUT = 0.6 -- seconds to fade all the way out
Fade.IN = 0.35 -- and to come all the way back
Fade.MIN_SHARE = 0.25 -- a short hop still takes this share of the full time
Fade.MAX_STEP = 0.1 -- a longer frame is a hitch (the first after a loading screen) and counts as this
Fade.INTRO = 1.3 -- the login and /reload fade-in
Fade.INTRO_WAIT = 0.3 -- wait after the loading screen goes, so it's seen
Fade.STEADY_DT = 1 / 25 -- a frame longer than this means the world is still streaming in
Fade.STEADY = 0.4 -- the fade-in waits for this many seconds of steady frames in a row
Fade.STEADY_CAP = 3 -- and starts anyway this long after the loading screen
Fade.INTRO_FALLBACK = 8 -- after PLAYER_ENTERING_WORLD it starts anyway
Fade.INTRO_SAFETY = 20 -- and after PLAYER_LOGIN, if the world never arrives
Fade.DEFAULT = { mode = "never", alpha = 0, mouseover = true, target = false, targetEnemy = false, delay = 4.5, opacity = 1 }
Fade.REPAINT = 1 -- a faded area at rest is repainted this often (in case of someone else's SetAlpha)
Fade.REREAD = 1 -- an area's settings are read again at least this often, even with no change heard

Fade.HUSH_OUT = 2.5 -- a hush eases its areas out this slowly (settling in by the fire)
Fade.WAKE = 1 -- Float: a change shows its area at least this long (even with a delay of 0)
Fade.FIGHT_OUT = 1.5 -- "In combat": dims this slowly as a fight starts (all the way down)
Fade.FIGHT_IN = 0.8 -- and comes back this calmly once it ends

local entries = {} -- key -> area
local hushes = {} -- name -> key prefixes (Fade.Hush)
local order = {} -- keys in registration order (stable ticks)
local ticker
local loginPhase = true -- until the fade-in starts, areas start at their goal
local loginAt, worldAt -- when PLAYER_LOGIN / PLAYER_ENTERING_WORLD fired
local tick = 0 -- check counter; an area's frames are read at most once per check

Fade.fighting = false
Fade.editMode = false
Fade.inInstance = false -- in a dungeon, raid, battleground or arena (from the zone events)
Fade.INSTANCE_KINDS = { party = true, raid = true, pvp = true, arena = true }
Fade.intro = true -- areas registering now start at 0 (if the fade-in is on)

local isSecret = DUI.IsSecret

-- Is the mouse over f? Secure frames (the buffs header) can return a secret
-- boolean from IsMouseOver. Then measure the cursor ourselves, and if even
-- the edges are secret, treat it as not over.
function Fade.Over(f)
    local ok, over = pcall(f.IsMouseOver, f)
    if ok and not isSecret(over) then return over == true end
    local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    if type(l) ~= "number" or type(r) ~= "number" or type(t) ~= "number" or type(b) ~= "number"
        or isSecret(l) or isSecret(r) or isSecret(t) or isSecret(b) then
        return false
    end
    local x, y = GetCursorPosition()
    local s = f:GetEffectiveScale()
    if type(x) ~= "number" or type(s) ~= "number" or isSecret(s) then return false end
    x, y = x / s, y / s
    return x >= l and x <= r and y >= b and y <= t
end

local function motionOn() return not (DUI.Motion and not DUI.Motion.On()) end

-- The fade-in runs when General asks for it and motion is on.
local function introWanted()
    local g = DUI.DB and DUI.DB.General and DUI.DB.General()
    return g ~= nil and g.fadeIn == true and motionOn()
end

local function readOpacity(s)
    local o = type(s) == "table" and s.opacity
    if type(o) ~= "number" then return Fade.DEFAULT.opacity end
    return math.max(0, math.min(1, o))
end

-- Float (mode = "float"): hidden out of combat, shown in combat and briefly
-- after a change it reports (Fade.Wake). Faded opacity, mouseover, target and
-- delay stay the area's own. An area registered with float = false has no
-- such option (target, focus, chat come and go their own way).
local function floats(e, s)
    return e.float ~= false and type(s) == "table" and s.mode == "float"
end

-- Bumped by every setting change: each area's kept choices are read again then.
local readGen = 0
local stepAt = 0 -- GetTime() at the last tick: the kept choices age by it

-- Fade groups: which group each area id ("scope:path") is in. Rebuilt on the
-- same rule as the kept choices below, so a profile written in place is seen
-- within Fade.REREAD. Only groups that have settings count: a new group has
-- none until its first member joins.
local groupIndex = { gen = -1, at = -1, of = {}, any = false }
local groupNear = {} -- group id -> GetTime() a member was last wanted (or a wake's end)

-- The saved groups, or nil before login (reading earlier would make the
-- settings before the game has loaded them).
local function savedGroups()
    if not DUI.loggedIn then return nil end
    local list = DUI:Get("general", "fadeGroups")
    return type(list) == "table" and list or nil
end

local function groupsNow()
    local k = groupIndex
    -- Before login the settings don't exist yet, and reading them would make
    -- them early (an options row can ask while the files load).
    if not DUI.loggedIn then return k end
    if k.gen == readGen and stepAt - k.at < Fade.REREAD then return k end
    k.gen, k.at = readGen, stepAt
    wipe(k.of)
    k.any = false
    local list = savedGroups()
    if list == nil then return k end
    for _, g in ipairs(list) do
        if type(g) == "table" and type(g.fade) == "table" and type(g.members) == "table" and g.id ~= nil then
            for id, on in pairs(g.members) do
                if on == true and k.of[id] == nil then k.of[id] = g; k.any = true end
            end
        end
    end
    return k
end

local function idOf(e)
    if type(e.path) ~= "string" then return nil end
    if e.gidPath ~= e.path then e.gidPath, e.gid = e.path, tostring(e.scope) .. ":" .. e.path end
    return e.gid
end

-- The group an area is in, or nil.
local function groupOf(e)
    local id = idOf(e)
    if id == nil then return nil end
    return groupsNow().of[id]
end

-- The group the area whose settings live at scope/path is in, or nil.
function Fade.GroupOf(scope, path)
    return groupsNow().of[tostring(scope) .. ":" .. tostring(path)]
end

-- The settings table an area reads: its group's, else its own.
function Fade.Settings(e)
    local g = groupOf(e)
    if g then return g.fade, g end
    return e.path and DUI:Get(e.scope, e.path) or nil
end

-- An area's choices, validated: a bad or missing value falls back. opacity is
-- where it sits while shown, and the faded alpha never goes above it. Float
-- stands in for the mode as out of combat.
-- The ticker asks for every area ten times a second, so the answer is kept
-- until a setting changes. A write that skips DUI:Set (a profile filled in place)
-- is still picked up within about Fade.REREAD seconds.
local readFresh
function Fade.Read(e)
    local c = e.readKept
    if c and c.gen == readGen and stepAt - c.at < Fade.REREAD then
        return c[1], c[2], c[3], c[4], c[5], c[6]
    end
    c = c or {}
    e.readKept = c
    c.gen, c.at = readGen, stepAt
    c[1], c[2], c[3], c[4], c[5], c[6] = readFresh(e)
    return c[1], c[2], c[3], c[4], c[5], c[6]
end

function readFresh(e)
    -- An area with no setting of its own never fades by itself; it only
    -- follows the hushes (a flight path, the campfire).
    local s, group = Fade.Settings(e)
    local d = Fade.DEFAULT
    local mode, alpha, mouseover, delay, opacity, target
    if type(s) ~= "table" then
        mode, alpha, mouseover, delay, opacity, target = d.mode, d.alpha, d.mouseover, d.delay, d.opacity, d.target
    else
        mode = (s.mode == "ooc" or s.mode == "always" or s.mode == "combat") and s.mode or "never"
        opacity = readOpacity(s)
        alpha = type(s.alpha) == "number" and math.max(0, math.min(opacity, s.alpha)) or math.min(opacity, d.alpha)
        delay = type(s.delay) == "number" and math.max(0, s.delay) or d.delay
        mouseover = s.mouseover ~= false
        -- Show with a target: true, or "enemy" when only an attackable target counts.
        target = s.target == true and (s.targetEnemy == true and "enemy" or true)
    end
    -- An area with nothing to say in a fight (the loot log) floats like "until
    -- mouseover": only its own changes bring it back.
    if floats(e, s) then mode = e.fights == false and "always" or "ooc" end
    -- A group on Float with a member that can't float (the target frame): that
    -- member fades out of combat instead of never fading.
    if group and s.mode == "float" and e.float == false then mode = "ooc" end
    return mode, alpha, mouseover, delay, opacity, target
end

-- Do you have a target? With enemy, only one you can attack (a quest giver or
-- vendor doesn't count). A secret answer counts as no.
function Fade.HasTarget(enemy)
    local ok, yes = pcall(UnitExists, "target")
    if not (ok and not isSecret(yes) and yes == true) then return false end
    if not enemy then return true end
    if type(UnitCanAttack) ~= "function" then return false end
    local okA, can = pcall(UnitCanAttack, "player", "target")
    return okA and not isSecret(can) and can == true
end

-- The opacity of the area whose settings live at scope/path.
function Fade.Opacity(scope, path)
    return readOpacity(DUI:Get(scope, path))
end

-- Which Fade page card (an options section id) each area sits in, by
-- "scope:path." (filled by Fade.HubGroups).
local partOf = {}
local partGen = 0 -- bumped when partOf is filled again, so each area looks its card up once

-- Fade only in the open world, for one card of the Fade page (an options
-- section id). A card the player never set follows the switch for everything.
local asideKept = {}
local function openWorldOnly(part)
    -- Asked for every area each tick: read once a tick (and again after a setting change).
    local k = asideKept
    if k.tick ~= tick or k.gen ~= readGen then
        local g = DUI.DB and DUI.DB.General and DUI.DB.General()
        k.tick, k.gen = tick, readGen
        k.all = g ~= nil and g.fadeOpenWorldOnly == true
        k.parts = g ~= nil and type(g.fadeOpenWorldParts) == "table" and g.fadeOpenWorldParts or nil
    end
    local own = part ~= nil and k.parts ~= nil and k.parts[part] or nil
    if type(own) == "boolean" then return own end
    return k.all
end
Fade.OpenWorldOnly = openWorldOnly

-- Inside an instance with "Fade only in the open world" on for its card, an
-- area shows as if its fade were Never (fights there need everything).
function Fade.Aside(e)
    if not Fade.inInstance then return false end
    if e == nil or type(e.path) ~= "string" then return openWorldOnly(nil) end
    if e.partGen ~= partGen then
        e.partGen, e.part = partGen, partOf[tostring(e.scope) .. ":" .. e.path .. "."]
    end
    return openWorldOnly(e.part)
end

-- Where the player is, checked at login and after each zone change.
function Fade.CheckInstance()
    local inside = false
    if type(IsInInstance) == "function" then
        local ok, yes, kind = pcall(IsInInstance)
        if ok and not isSecret(yes) and not isSecret(kind) then
            inside = yes == true and Fade.INSTANCE_KINDS[kind] == true
        end
    end
    local changed = inside ~= Fade.inInstance
    Fade.inInstance = inside
    return changed
end

-- The options page on show (nil when the window is closed), read once a tick:
-- every area asks it on every tick.
local pageKept = {}
local function pageShown()
    local k = pageKept
    if k.tick == tick then return k.page end
    local P = DUI.OptionsPanel
    k.tick, k.page = tick, nil
    if P ~= nil and P.IsShown() then k.page = P.Current() or false end
    return k.page
end

local function forced(e)
    if DUI.Movers and DUI.Movers.unlocked == true then return true end
    if Fade.editMode or DUI.testMode == true then return true end
    local current = pageShown()
    if current == nil then return false end
    if current == Fade.HUB_PAGE then return Fade.HubShows(e) end
    if e.page == nil then return false end
    -- A single page id, or a list (an area shown on several pages).
    if type(e.page) == "table" then
        for _, id in ipairs(e.page) do
            if id == current then return true end
        end
        return false
    end
    return current == e.page
end

-- An area's frames, read at most once per check and only when needed (mouse,
-- movement, resting faded, or reconciling whole-fade ownership).
local function readFrames(e)
    local ok, list = DUI.SafeReturn(e.frames)
    e.list = ok and type(list) == "table" and list or {}
    e.listAt = tick
end

local function listOf(e)
    if e.listAt ~= tick then readFrames(e) end
    return e.list
end

local function overAny(list)
    for _, f in ipairs(list) do
        local shown = f:IsShown()
        if (isSecret(shown) or shown) and Fade.Over(f) then return true end
    end
    return false
end

-- Is the mouse on the area? An area whose frames can't answer (the client's
-- aura containers, a list hanging below its holder) provides its own `over`.
local function mouseOn(e)
    return (e.over and e.over() == true) or overAny(listOf(e))
end

-- Is the area in a hush (its key starts with one of the hush's prefixes)?
local function hushed(e)
    if next(hushes) == nil then return false end
    for _, prefixes in pairs(hushes) do
        for _, p in ipairs(prefixes) do
            if e.key:sub(1, #p) == p then return true end
        end
    end
    return false
end

-- Where an area should be now. Also stamps when it was last wanted.
function Fade.Goal(e, now)
    -- Leaving (Fade.Leave): invisible no matter what else asks, once its own
    -- delay has run out (it stays where it is until then).
    if e.gone then return e.leaveAt and e.to or 0 end
    local mode, alpha, mouseover, delay, opacity, target = Fade.Read(e)
    -- Never fades and nothing caps or hushes it: shown, whatever else is asked
    -- below (most areas, ten times a second). Its last-wanted time is left alone,
    -- as before: switched to a fade later, it fades without waiting the delay again.
    if mode == "never" and not e.cap and not e.peeking and next(hushes) == nil then return opacity end
    -- Stepped aside: shown, and back in the world the delay runs first.
    if Fade.Aside(e) then e.lastNear = now; return opacity end
    if Fade.showAll then e.lastNear = now; return opacity end
    if e.peeking then
        if Fade.Held() then return mode == "never" and opacity or alpha end
        e.peeking = nil
    end
    if forced(e) or (e.shownFor and next(e.shownFor)) then e.lastNear = now; return opacity end
    -- Hushed (sitting by a campfire): hidden out of combat, back on mouseover.
    -- The second return asks for the slow ease out.
    if hushed(e) and not (Fade.fighting or InCombatLockdown()) then
        if (e.wake and e.wake() == true) or mouseOn(e) then
            e.lastNear = now
            return opacity
        end
        return 0, Fade.HUSH_OUT
    end
    -- Never fades (the default) and nothing caps it: shown, without checking the
    -- mouse or wake (this runs for every area ten times a second).
    if mode == "never" and not e.cap then return opacity end
    -- In a group: the tick's group pass already asked this member (Fade.Step),
    -- and a member wanted this tick (or a wake still running) brings it back.
    local g = groupOf(e)
    local near
    if not (g and e.passAt == tick) then
        near = (e.wake and e.wake() == true) or (mouseover and mouseOn(e))
               or (target and Fade.HasTarget(target == "enemy"))
    end
    if g then
        local gn = groupNear[g.id]
        if gn and gn >= now then near = true
        elseif gn and gn > e.lastNear then e.lastNear = gn end
    end
    if near then
        e.lastNear = now
        e.peace = nil
        e.fought = nil
        return opacity
    end
    local goal, pace = opacity, nil
    local fighting = Fade.fighting or InCombatLockdown()
    if mode == "combat" and not fighting and e.fought and now - (Fade.peaceAt or 0) < delay then
        -- "In combat", a fight just ended: stay dimmed until the delay is up.
        goal, pace = alpha, Fade.FIGHT_OUT
    elseif mode == "combat" and not fighting then
        -- "In combat", between fights: shown, easing back calmly after one.
        e.lastNear = now
        e.peace = true
        e.fought = nil
        pace = Fade.FIGHT_IN
    elseif mode == "combat" and e.peace then
        -- A fight just started: dim at once, slowly. The delay is for the mouse
        -- leaving or a target cleared mid-fight.
        goal, pace = alpha, Fade.FIGHT_OUT
        e.fought = true
    elseif mode == "ooc" and fighting then
        e.lastNear = now
    elseif mode ~= "never" and now - e.lastNear >= delay then
        goal = alpha
        if mode == "combat" then e.fought = true end
    end
    if e.cap then
        -- The cap is told the goal it would lower, so it can tell its own fade from the mode's.
        local c = e.cap(goal)
        if type(c) == "number" and c < goal then goal = c end
    end
    return goal, pace
end

-- Fading as one picture. The client fades a frame by fading each piece, so the
-- world and the pieces underneath show through every layer (a bar inside a
-- portrait ring). A frame drawn to its own buffer fades as a whole. Per the
-- game's rule (Frame:SetIsFrameBuffer) its layers must be flattened first or
-- it may draw nothing. Requested per reason (why) and on while anyone wants
-- it. It only changes out of combat (bars and tiles are protected), so an
-- area that can fade keeps it on even at full, ready for a fight.
local wholeDue = {}
local wholeOn = setmetatable({}, { __mode = "k" })
local wholeAll = setmetatable({}, { __mode = "k" })

-- A frame drawn to its own buffer keeps its own opacity, not UIParent's (seen in
-- game: unit frames stayed over the AFK screen). While the whole UI is faded,
-- by the AFK screen or another addon, buffers come off so everything fades together.
local uiAway = false

local function setWhole(f, on)
    local flat, buffer = f.SetFlattensRenderLayers, f.SetIsFrameBuffer
    if type(flat) ~= "function" or type(buffer) ~= "function" then return end
    local ok
    if on then ok = DUI.SafeCall(flat, f, true) and DUI.SafeCall(buffer, f, true)
    else ok = DUI.SafeCall(buffer, f, false) and DUI.SafeCall(flat, f, false) end
    if ok then
        f.fadeWhole = on
        wholeOn[f] = on or nil
    end
end

-- How many frames have buffering enabled (including hidden frames).
function Fade.WholeCount()
    local n = 0
    for _ in pairs(wholeOn) do n = n + 1 end
    return n
end

local function wholeNow()
    for f in pairs(wholeDue) do
        wholeDue[f] = nil
        -- A frame asked once to stay whole-off never made its list of reasons.
        local whys, nots = f.fadeWhy, f.fadeNotWhole
        -- Unlocked, everything shows at full anyway, and a frame drawn to its
        -- own buffer can vanish while it's dragged, so none is.
        local unlocked = DUI.Movers ~= nil and DUI.Movers.unlocked == true
        local on = whys ~= nil and next(whys) ~= nil and not uiAway and not unlocked and not (nots and next(nots))
        if (f.fadeWhole == true) ~= on then setWhole(f, on) end
    end
end

-- Bars drawn partly in MOD blend ignore alpha, so after a paint, and after the
-- whole screen's alpha changes, their layers are brought to their frames'
-- alpha (Style.FollowMods), once per step.
local modsDue = false
local function followMods()
    modsDue = false
    local Style = DUI.Style
    if Style and Style.FollowMods then DUI.SafeCall(Style.FollowMods) end
end

-- Checks whether UIParent is faded and moves the buffers with it. Any change
-- of its alpha is told once ("UIAlpha"), whoever made it: another addon fading
-- the whole UI is seen on the next step, and a repeat of the same alpha is not
-- told again.
local uiSeen = 1
function Fade.CheckUIAway()
    local a = UIParent:GetAlpha()
    if type(a) ~= "number" or (issecretvalue and issecretvalue(a)) then return end
    if a ~= uiSeen then
        uiSeen = a
        DUI.Fire("UIAlpha", a)
        followMods()
    end
    local away = a < 0.999
    if away == uiAway then return end
    uiAway = away
    for f in pairs(wholeAll) do wholeDue[f] = true end
    DUI.AfterCombat(wholeNow, "fade:whole")
end

DUI.On("UnlockChanged", function()
    for f in pairs(wholeAll) do wholeDue[f] = true end
    DUI.AfterCombat(wholeNow, "fade:whole")
end)

function Fade.Whole(f, why, on)
    wholeAll[f] = true
    local whys = f.fadeWhy
    if not whys then
        if not on then return end
        whys = {}
        f.fadeWhy = whys
    end
    if whys[why] == (on or nil) then return end
    whys[why] = on or nil
    wholeDue[f] = true
    DUI.AfterCombat(wholeNow, "fade:whole")
end

-- Keeps a frame from fading as one picture while anyone asks (why: a key per
-- asker). A frame drawn to its own buffer draws over what sits on its layer
-- just above it: a cast bar hung under the player frame went behind it.
function Fade.NotWhole(f, why, on)
    if type(f) ~= "table" then return end
    local nots = f.fadeNotWhole
    if not nots then
        if not on then return end
        nots = {}
        f.fadeNotWhole = nots
    end
    if nots[why] == (on or nil) then return end
    nots[why] = on or nil
    wholeAll[f] = true
    wholeDue[f] = true
    DUI.AfterCombat(wholeNow, "fade:whole")
end

-- The list as it was last asked to fade whole, so a frame of a fade (every
-- frame while it moves) that finds the same frames asks nothing again.
local function sameAsSynced(e, list)
    local snap = e.wholeSnap
    if not (snap and e.wholeSyncedOn) then return false end
    local n = 0
    for i, f in ipairs(list) do
        if snap[i] ~= f then return false end
        n = i
    end
    return snap[n + 1] == nil
end

-- A list may be refilled in place, so keep membership separately. Each area
-- owns its own reason: leaving one area must not clear another area's request
-- or the unit frames' range fade. Retain the token and membership on re-register.
local function syncWhole(e)
    local on = e.whole and (e.now < 1 or Fade.Read(e) ~= "never")
    local owned = e.wholeFrames
    if not owned then
        if not on then return end
        owned = {}
        e.wholeFrames = owned
    end
    local list = on and listOf(e)
    if on and sameAsSynced(e, list) then return end
    local pass = (e.wholePass or 0) + 1
    e.wholePass = pass
    local snap = e.wholeSnap or {}
    e.wholeSnap = snap
    local n = 0
    if on then
        for _, f in ipairs(list) do
            owned[f] = pass
            Fade.Whole(f, e.wholeKey, true)
            n = n + 1
            snap[n] = f
        end
    end
    for i = n + 1, #snap do snap[i] = nil end
    e.wholeSyncedOn = on
    for f, seen in pairs(owned) do
        if not on or seen ~= pass then
            owned[f] = nil
            Fade.Whole(f, e.wholeKey, false)
        end
    end
end

-- Paints every frame of the area and records which ones were painted.
local function paint(e)
    syncWhole(e)
    if e.held then return end
    modsDue = true
    local seen = e.seen or {}
    e.seen = seen
    -- Frames left painted below full, so one that leaves the list faded and
    -- comes back after the area is full again still gets painted.
    local dim = e.dim
    if not dim then
        dim = setmetatable({}, { __mode = "k" })
        e.dim = dim
    end
    local faded = e.now < 1 or nil
    local n = 0
    for _, f in ipairs(e.list) do
        if e.paint then e.paint(f, e.now) else f:SetAlpha(e.now) end
        dim[f] = faded
        n = n + 1
        seen[n] = f
    end
    for i = n + 1, #seen do seen[i] = nil end
    e.paintedAt = GetTime()
end

-- A frame joined (or left) since the last paint: a raid member, a window.
local function newcomers(e)
    local list, seen = e.list, e.seen
    if not seen then return true end
    local n = 0
    for i, f in ipairs(list) do
        if seen[i] ~= f then return true end
        n = i
    end
    return seen[n + 1] ~= nil
end

-- Starts an ease from where it is to goal (dur given, or based on distance).
local function ease(t) return t * t * (3 - 2 * t) end
-- Ease-out: moves from the first frame and settles softly. Used for the long
-- paced fades (a fight's, a hush's), where smoothstep read as a wait then a rush.
local function easeOut(t) return math.sin(t * math.pi / 2) end

local function aim(e, goal, dur, curve)
    if e.to == goal and not dur then return end
    e.from, e.to, e.t = e.now, goal, 0
    local full = goal > e.now and Fade.IN or Fade.OUT
    e.dur = dur or full * math.max(Fade.MIN_SHARE, math.abs(goal - e.now))
    e.curve = curve or ease
end

-- A leaving area that has reached invisible tells its owner, once.
local function leftNow(e)
    if not (e.gone and e.leaveDone and not e.leaveAt and e.now == 0) then return end
    local done = e.leaveDone
    e.leaveDone = nil
    DUI.SafeCall(done)
end

-- Advances every moving area by one frame. Returns false once all have arrived.
function Fade.Animate(dt)
    dt = math.min(dt, Fade.MAX_STEP)
    local moving = false
    for _, key in ipairs(order) do
        local e = entries[key]
        if e.now ~= e.to then
            e.t = e.t + dt
            -- t below 0 means still waiting for the login ripple to reach it.
            local p = e.dur > 0 and math.max(0, math.min(1, e.t / e.dur)) or 1
            e.now = p >= 1 and e.to or e.from + (e.to - e.from) * (e.curve or ease)(p)
            paint(e)
            if e.now ~= e.to then moving = true else leftNow(e) end
        end
    end
    if modsDue then followMods() end
    return moving
end

local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function(self, dt)
    if not Fade.Animate(dt) then self:Hide() end
end)
Fade.driver = driver

local leaveNow -- (Fade.Leave)

-- An area that never fades, resting at full, with nothing that could move it:
-- most areas, most of the time. Fade.Step goes past these. Only right while
-- nothing is hushed.
local function resting(e, now)
    local c = e.readKept
    return e.now == 1 and e.to == 1 and c ~= nil and c[1] == "never" and c[5] == 1
        and c.gen == readGen and now - c.at < Fade.REREAD
        and not (e.cap or e.gone or e.leaveAt or e.peeking or e.wholeSyncedOn)
        and (e.wholeFrames == nil or next(e.wholeFrames) == nil)
        and (e.dim == nil or next(e.dim) == nil)
end

-- One area's check: its goal, and a paint where one is due. True while it has to move.
local function stepArea(e, now, snap)
    local jumped = false
    local painted = e.paintedAt
    -- A leaving area whose delay has run out goes now, on the same check
    -- as the areas sharing its settings.
    if e.leaveAt and now >= e.leaveAt then leaveNow(e) end
    if not (Fade.intro and loginPhase and e.introStart) then
        local goal, pace = Fade.Goal(e, now)
        if snap then
            jumped = e.now ~= goal or e.to ~= goal
            e.now, e.from, e.to = goal, goal, goal
        elseif pace and e.to ~= goal then
            aim(e, goal, pace * math.max(Fade.MIN_SHARE, math.abs(goal - e.now)), easeOut)
        else
            aim(e, goal)
        end
    end
    if e.now ~= e.to then
        listOf(e)
    elseif jumped then
        listOf(e)
        paint(e)
    elseif e.now ~= 1 then
        -- Resting below full: repainted for a frame that joined, and every so often in
        -- case of someone else's SetAlpha (per-tick repaints cost about 40 range
        -- checks per tick on a faded raid).
        listOf(e)
        if newcomers(e) or now - (e.paintedAt or 0) >= Fade.REPAINT then paint(e) end
    elseif e.dim and next(e.dim) ~= nil then
        -- Full, but a frame painted faded is away (a window hidden after the
        -- fight): when it's shown again it would keep that alpha.
        listOf(e)
        if newcomers(e) then paint(e) end
    end
    -- A frame can leave, or its fade become Never, without any alpha change.
    -- Only areas currently needing whole-fading read their lists here. A
    -- paint just now has done it already.
    if e.paintedAt == painted then syncWhole(e) end
    return e.now ~= e.to
end

-- Updates every area's goal and starts the driver if any has to move.
function Fade.Step()
    local now = GetTime()
    stepAt = now
    -- The fade-in waits for the loading screen. These start it if that never
    -- reports being gone.
    if loginPhase and ((worldAt and now - worldAt >= Fade.INTRO_FALLBACK)
                       or (loginAt and now - loginAt >= Fade.INTRO_SAFETY)) then
        Fade.StartIntro()
    end
    tick = tick + 1
    Fade.CheckUIAway()
    -- Fade groups: ask each member first, so whatever brings one back brings
    -- the whole group on this same tick, whichever is checked first.
    local gk = groupsNow()
    if gk.any then
        for _, key in ipairs(order) do
            local e = entries[key]
            local g = not e.gone and gk.of[idOf(e) or ""] or nil
            if g then
                local mode, _, mouseover, _, _, target = Fade.Read(e)
                local near = false
                if mode ~= "never" then
                    near = (e.shownFor ~= nil and next(e.shownFor) ~= nil) or (e.wake and e.wake() == true)
                           or (mouseover and mouseOn(e)) or (target and Fade.HasTarget(target == "enemy")) or false
                end
                e.passAt = tick
                if near then groupNear[g.id] = now end
            end
        end
    end
    local moving, snap = false, not motionOn()
    local calm = next(hushes) == nil
    for _, key in ipairs(order) do
        local e = entries[key]
        if not (calm and resting(e, now)) and stepArea(e, now, snap) then moving = true end
    end
    if modsDue then followMods() end
    if moving then driver:Show() end
end

-- def needs a key and a frames function, plus the scope and path of the area's
-- fade setting (no path: it never fades by itself and only follows the hushes). page is the options page (an id or a list) that shows it. The
-- optional functions cap (an opacity limit), wake, over (whether the mouse is on
-- it, when its frames can't tell) and paint (sets the alpha itself) tune it.
-- float = false drops the "Only when something changes" choice, and whole = true
-- fades the area as one picture (Fade.Whole), for frames with overlapping pieces.
-- fights = false keeps a floating area away in a fight too, for one that only
-- matters when it changes.
function Fade.Register(def)
    assert(type(def.key) == "string" and type(def.frames) == "function", "Fade.Register: key and frames")
    assert(def.float == nil or def.float == false, "Fade.Register: float")
    assert(def.fights == nil or def.fights == false, "Fade.Register: fights")
    if Fade.intro and loginPhase and not introWanted() then Fade.intro = false end
    if loginPhase then Fade.CheckInstance() end -- before the zone events, so it starts where it belongs
    local old = entries[def.key]
    local e = { key = def.key, scope = def.scope, path = def.path, frames = def.frames, page = def.page,
                cap = def.cap, wake = def.wake, over = def.over, paint = def.paint, float = def.float, whole = def.whole,
                fights = def.fights }
    e.wholeKey = old and old.wholeKey or ("fade:" .. def.key)
    e.wholeFrames, e.wholePass = old and old.wholeFrames, old and old.wholePass
    readFrames(e)
    local now = GetTime()
    if old then
        e.now, e.from, e.to, e.t, e.dur = old.now, old.from, old.to, old.t, old.dur
        e.lastNear, e.held, e.introStart = old.lastNear, old.held, old.introStart
        -- A leaving area keeps going, or its owner never hears it's gone.
        e.gone, e.leaveAt, e.leaveOut, e.leaveDone = old.gone, old.leaveAt, old.leaveOut, old.leaveDone
    else
        order[#order + 1] = def.key
        e.t, e.dur = 0, 0
        e.lastNear = now
        if loginPhase and Fade.intro then
            e.now, e.from, e.to, e.introStart = 0, 0, 0, true
        elseif loginPhase then
            -- Login without the fade-in: start where it belongs (bars set to fade start
            -- faded instead of shown for the delay first).
            local _, _, _, delay = Fade.Read(e)
            e.lastNear = now - delay - 1
            local goal = Fade.Goal(e, now)
            e.now, e.from, e.to = goal, goal, goal
        else
            e.now, e.from, e.to = 1, 1, 1
        end
    end
    entries[def.key] = e
    if e.now ~= 1 then paint(e) else syncWhole(e) end
    if not ticker then ticker = C_Timer.NewTicker(Fade.TICK, Fade.Step) end
end

-- An area that just appeared (the target frame, after having no target):
-- from invisible to where it belongs over dur. Nothing with motion off, during
-- the login fade-in, or while held.
function Fade.Arrive(key, dur)
    local e = entries[key]
    if not e or e.held or loginPhase or not motionOn() then return end
    listOf(e)
    e.now = 0
    aim(e, Fade.Goal(e, GetTime()), dur)
    paint(e)
    driver:Show()
end

-- How long a leaving area still waits for its own fade, or nil when that fade
-- isn't holding it up right now. While its settings keep it shown (a target
-- frame in a fade group with the player frame, shown with a target), it stays
-- its delay after it was last wanted, as the areas sharing those settings do.
local function leaveWait(e, now)
    if e.held or loginPhase or e.peeking or Fade.showAll then return nil end
    local mode, alpha, _, delay, opacity = Fade.Read(e)
    if mode == "never" or Fade.Aside(e) or forced(e) or (e.shownFor and next(e.shownFor)) then return nil end
    local fighting = Fade.fighting or InCombatLockdown()
    if (mode == "ooc" and fighting) or (mode == "combat" and not fighting) then return nil end
    if hushed(e) and not fighting then return nil end
    -- Already fading or faded: nothing holds it.
    if e.to < opacity or opacity <= alpha then return nil end
    local last = e.lastNear or now
    local g = groupOf(e)
    local gn = g and groupNear[g.id]
    if gn and gn > last then last = gn end
    -- No time left (a delay of 0) still waits for the next check, so it starts
    -- with the others and at their pace.
    return math.max(0, last + delay - now)
end

-- Starts the way out: over dur, or at the fade's own pace with none given.
function leaveNow(e, dur)
    e.leaveAt = nil
    listOf(e)
    if motionOn() then
        aim(e, 0, dur)
        driver:Show()
    else
        e.now, e.from, e.to = 0, 0, 0
        paint(e)
    end
    local out = e.leaveOut
    e.leaveOut = nil
    if out then DUI.SafeCall(out, e.now ~= e.to and e.dur or 0) end
    leftNow(e)
end

-- An area that's leaving (the target frame, its unit gone): to invisible, and
-- kept there until Fade.Back. Set to fade and held up by its settings, it waits
-- its delay and fades at the fade's own pace, so it goes with the areas set the
-- same way; otherwise it goes now over dur. Instant with motion off.
-- out(seconds) runs as it starts to go, done() once it's invisible. Returns
-- false when it can't (held, the login fade-in): the caller goes on its own.
function Fade.Leave(key, dur, out, done)
    local e = entries[key]
    if not e then return false end
    local now = GetTime()
    local wait = not e.gone and leaveWait(e, now) or nil
    e.gone = true
    e.leaveAt, e.leaveOut, e.leaveDone = nil, out, done
    if e.held or loginPhase then
        e.leaveOut, e.leaveDone = nil, nil
        return false
    end
    if wait then
        e.leaveAt = now + wait
    else
        leaveNow(e, dur)
    end
    return true
end

-- It's back (or hidden for good), so its goal is its own again. Eased there
-- now rather than at the next check.
function Fade.Back(key)
    local e = entries[key]
    if not (e and e.gone) then return end
    e.gone = nil
    e.leaveAt, e.leaveOut, e.leaveDone = nil, nil, nil
    if e.held or loginPhase then return end
    listOf(e)
    local goal = Fade.Goal(e, GetTime())
    if motionOn() then
        aim(e, goal)
        driver:Show()
    else
        e.now, e.from, e.to = goal, goal, goal
        paint(e)
    end
end

-- Float: something the area shows changed (a buff gained or lost, your health).
-- It comes back and floats away its delay after the last change (at least
-- Fade.WAKE). Just a timestamp, since health can fire many times a second; the
-- next check eases it in.
function Fade.Wake(key)
    local e = entries[key]
    if e == nil then return end
    -- Health fires this many times a second per tile: the kept choices answer
    -- for most areas, since a floating one always reads as "ooc" or "always".
    local mode = Fade.Read(e)
    if mode == "never" or mode == "combat" then return end
    local s, g = Fade.Settings(e)
    if not floats(e, s) then return end
    local delay = type(s.delay) == "number" and math.max(0, s.delay) or Fade.DEFAULT.delay
    local at = GetTime() + math.max(0, Fade.WAKE - delay)
    e.lastNear = math.max(e.lastNear or 0, at)
    if g then groupNear[g.id] = math.max(groupNear[g.id] or 0, at) end
end

-- Does the area float (Visible: Only when something changes)? A module skips
-- its watching when none of its areas do.
function Fade.Floats(key)
    local e = entries[key]
    return e ~= nil and floats(e, (Fade.Settings(e)))
end

-- Float everything (General > Fade): on while every area that can float does.
-- Turning it on picks float for all of them; off puts each floating one back
-- to its default.
local function floatable(e) return e.float ~= false and type(e.path) == "string" end

local defaultMode

local function deepCopy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = deepCopy(x) end
    return out
end

-- A copy of the saved groups to change and write back whole.
local function copyGroups()
    local out = {}
    local list = savedGroups()
    for i, g in ipairs(type(list) == "table" and list or {}) do
        out[i] = deepCopy(g)
    end
    return out
end
Fade.CopyGroups = copyGroups

-- Sets one fade field of a group (by id) and saves the groups.
function Fade.SetGroupField(id, field, value)
    local list = copyGroups()
    for _, g in ipairs(list) do
        if g.id == id then
            g.fade = type(g.fade) == "table" and g.fade or deepCopy(Fade.DEFAULT)
            g.fade[field] = value
        end
    end
    DUI:Set("general", "fadeGroups", list)
end

-- What the "only when something changes" switch sets: every area that can
-- float and isn't in a group, then every group with a member that can.
local function floatTargets()
    local out, can = {}, {}
    local gk = groupsNow()
    for _, key in ipairs(order) do
        local e = entries[key]
        if floatable(e) then
            local g = gk.of[idOf(e)]
            if g then
                can[g.id] = true
            else
                out[#out + 1] = { id = e.scope .. ":" .. e.path,
                    get = function() return DUI:Get(e.scope, e.path .. ".mode") end,
                    set = function(v) DUI:Set(e.scope, e.path .. ".mode", v) end,
                    default = function() return defaultMode(e) end }
            end
        end
    end
    local list = savedGroups()
    for _, g in ipairs(type(list) == "table" and list or {}) do
        if type(g) == "table" and can[g.id] then
            local id = g.id
            out[#out + 1] = { id = "group:" .. tostring(id),
                get = function()
                    local found = Fade.GroupById(id)
                    return found and found.fade and found.fade.mode
                end,
                set = function(v) Fade.SetGroupField(id, "mode", v) end,
                default = function() return Fade.DEFAULT.mode end }
        end
    end
    return out
end

-- A saved group by its id, or nil.
function Fade.GroupById(id)
    local list = savedGroups()
    for _, g in ipairs(type(list) == "table" and list or {}) do
        if type(g) == "table" and g.id == id then return g end
    end
end

function Fade.AllFloat()
    local any = false
    for _, t in ipairs(floatTargets()) do
        any = true
        if t.get() ~= "float" then return false end
    end
    return any
end

-- Every area that has a fade setting, in order (DaylightUI.API's FadeAreas).
function Fade.Areas()
    local out = {}
    for _, key in ipairs(order) do
        local e = entries[key]
        if e and type(e.path) == "string" then
            out[#out + 1] = { key = key, scope = e.scope, path = e.path, float = e.float ~= false }
        end
    end
    return out
end

-- One fade choice for every area at once, the player's own pick from a
-- plugin's page (DaylightUI.API's SetFadeAll). Float skips the areas that
-- can't. False for a field that isn't one of these.
Fade.SET_ALL = { mode = "string", alpha = "number", mouseover = "boolean", target = "boolean", delay = "number" }
function Fade.SetAll(field, value)
    if Fade.SET_ALL[field] == nil or type(value) ~= Fade.SET_ALL[field] then return false end
    DUI.Batch(function()
        for _, a in ipairs(Fade.Areas()) do
            local path = a.path .. "." .. field
            if not (field == "mode" and value == "float" and not a.float) and DUI:Get(a.scope, path) ~= nil then
                DUI:Set(a.scope, path, value)
            end
        end
        local list = copyGroups()
        if #list > 0 then
            for _, g in ipairs(list) do
                if type(g.fade) == "table" then g.fade[field] = value end
            end
            DUI:Set("general", "fadeGroups", list)
        end
    end)
    return true
end

function defaultMode(e)
    local defaults
    if e.scope == "general" then defaults = DUI.DB.GENERAL_DEFAULTS
    else
        local mod = DUI:GetModule(e.scope)
        defaults = mod and mod.defaults
    end
    local m = type(defaults) == "table" and DUI.DB.GetPath(defaults, e.path .. ".mode")
    if type(m) ~= "string" or m == "float" then return Fade.DEFAULT.mode end
    return m
end

-- Turning it on remembers each part's own pick, so turning it off puts that
-- back instead of the default.
function Fade.SetAllFloat(on)
    local saved = DUI:Get("general", "fadeAllWas")
    local was = {}
    if not on and type(saved) == "table" then
        for k, v in pairs(saved) do was[k] = v end
    end
    -- Every part was already on it before: off then means each part's default,
    -- or the switch could never go off.
    local targets = floatTargets()
    local allFloat = not on
    if not on then
        for _, t in ipairs(targets) do
            if was[t.id] ~= "float" then allFloat = false end
        end
    end
    for _, t in ipairs(targets) do
        local id = t.id
        local mode = t.get()
        if on then
            if type(mode) == "string" then was[id] = mode end
            t.set("float")
        elseif mode == "float" and (allFloat or was[id] ~= "float") then
            local back = not allFloat and was[id]
            if type(back) ~= "string" or Fade.MODES[back] == nil or back == "float" then back = t.default() end
            t.set(back)
        end
    end
    DUI:Set("general", "fadeAllWas", on and was or {})
end

-- A module takes over the alpha for a while (the buffs Edit Mode preview).
function Fade.Hold(key, on)
    local e = entries[key]
    if not e then return end
    e.held = on and true or nil
    -- Repaint with its frames re-read, since the area's list may have changed
    -- meanwhile (the chat's style switched).
    if not on then readFrames(e); paint(e) end
end

-- Paints an area's frames now, its list read again: for a frame that changed
-- areas. Resting at full an area never reads its list, so a frame joining it
-- would keep the alpha its old area gave it.
function Fade.Repaint(key)
    local e = entries[key]
    if not e then return end
    readFrames(e)
    paint(e)
end

-- Keeps an area shown while any reason (why) asks: it eases to its opacity, and back once none do.
function Fade.Show(key, why, on)
    local e = entries[key]
    if not e then return end
    on = on and true or nil
    e.shownFor = e.shownFor or {}
    if e.shownFor[why] == on then return end
    e.shownFor[why] = on
    if e.held or loginPhase then return end
    listOf(e)
    local goal = Fade.Goal(e, GetTime())
    if motionOn() then
        aim(e, goal)
        driver:Show()
    else
        e.now, e.from, e.to = goal, goal, goal
        paint(e)
    end
end

-- A feature quiets some areas for a while (the campfire hides bars and unit
-- frames while you sit). Every area whose key starts with one of prefixes
-- slowly eases to 0 out of combat. The mouse, a fight, unlock, test mode and
-- the area's options page still show it.
-- Every area straight to where it's going (a hush put on or lifted with snap).
local function snapAll()
    local now = GetTime()
    for _, key in ipairs(order) do
        local e = entries[key]
        local goal = Fade.Goal(e, now)
        if e.now ~= goal or e.to ~= goal then
            e.now, e.from, e.to = goal, goal, goal
            listOf(e)
            paint(e)
        end
    end
end

-- snap: the areas are gone at once (a scene coming back settled after a reload).
function Fade.Hush(name, prefixes, snap)
    hushes[name] = prefixes
    if snap then snapAll() end
end

-- Lifts a hush: the areas come back at normal speed, or at once with snap.
function Fade.Unhush(name, snap)
    if hushes[name] == nil then return end
    hushes[name] = nil
    if snap then snapAll() end
end

function Fade.Hushed() return next(hushes) ~= nil end

-- General's "Fade everything on a flight path": the whole UI hushes while you
-- ride a flight master's taxi and comes back as you land. The flight timer
-- isn't a fade area, so it stays.
function Fade.CheckFlight()
    local g = DUI.DB and DUI.DB.General and DUI.DB.General()
    local flying = type(UnitOnTaxi) == "function" and UnitOnTaxi("player") == true
    if g ~= nil and g.fadeOnFlight == true and flying then
        Fade.Hush("flight", { "" })
    else
        Fade.Unhush("flight")
    end
end

-- The taxi flag can trail the control events by a moment, so look again.
local function checkFlightSoon()
    Fade.CheckFlight()
    C_Timer.After(0.5, Fade.CheckFlight)
    C_Timer.After(2, Fade.CheckFlight)
end
DUI.RegisterEvent("PLAYER_CONTROL_LOST", checkFlightSoon)
DUI.RegisterEvent("PLAYER_CONTROL_GAINED", checkFlightSoon)
DUI.RegisterEvent("PLAYER_ENTERING_WORLD", checkFlightSoon)

-- The "Show everything" key: every area shows at its opacity until pressed
-- again, then whatever is set to fade goes back to it right away instead of
-- waiting out its delay. Only alpha changes, so it works in a fight too.
function Fade.ToggleShowAll()
    Fade.showAll = not Fade.showAll or nil
    if not Fade.showAll then
        for _, key in ipairs(order) do entries[key].lastNear = -math.huge end
    end
    Fade.Step()
end

DUI.FadeShowAll = Fade.ToggleShowAll
-- Every Daylight UI key sits in its own section of the game's Key Bindings, named by this.
_G.BINDING_HEADER_DAYLIGHTUI = "Daylight UI"
DUI.WithLanguage(function()
    _G.BINDING_NAME_DAYLIGHTUI_SHOWALL = DUI.L["Fade Toggle"]
end)

-- The game draws the minimap's dots (your arrow, quest marks, tracking,
-- party) at full strength regardless of its parents' alpha. So whoever fades
-- the map all the way out sets the map's own alpha to 0 meanwhile: the info
-- panel's fade (the login fade-in too), the AFK screen and the NPC scene
-- (UIParent's alpha). Never hide it: hidden and shown again, the game's map
-- came back blank (at every login and after each NPC talk in town). Its own
-- alpha is restored to what it was once nobody holds it.
-- When the info panel holds the map, it sets the map's alpha itself
-- (Fade.mapFollow): it's then asked again on every call, since the AFK
-- screen and the NPC scene call this on each step of their fade.
local mapAway, mapAlphaBefore = {}, nil
function Fade.MapIsAway() return next(mapAway) ~= nil end

-- The map's own alpha at 0 still leaves the arrow and dots on screen (seen in
-- game), but they shrink with the game's icon scale. So a map out of sight
-- takes its icons to 0, and back to Edit Mode's minimap Icon Scale (a slider
-- step in the layout) when it comes back. Its picture, spot and alpha are left
-- alone, so this can't blank it.
Fade.MAP_ICON_SCALE = { min = 50, max = 200, step = 10 }

function Fade.MapIconScale()
    local sys, set = Enum and Enum.EditModeSystem, Enum and Enum.EditModeMinimapSetting
    local EM, S = DUI.EditMode, Fade.MAP_ICON_SCALE
    local stored = EM and sys and set and sys.Minimap ~= nil and set.IconScale ~= nil
        and EM.ActiveSetting(sys.Minimap, nil, set.IconScale)
    if type(stored) == "number" then return (stored * S.step + S.min) / 100 end
    return 1
end

-- UIParent's own alpha, for whatever fades the whole UI (the AFK screen, the
-- NPC scene). 3D models ignore their parents' alpha, UIParent's too, so
-- CheckUIAway tells everyone ("UIAlpha") and whoever draws a model sets the
-- model's own.
--
-- owner: who is fading it ("afk", "npc"). Each keeps its own alpha and the UI
-- shows the lowest, so one putting the UI back doesn't undo the other's fade.
local uiWants = {}
function Fade.SetUIAlpha(a, owner)
    owner = owner or "ui"
    uiWants[owner] = (type(a) == "number" and a < 1) and a or nil
    local low = 1
    for _, v in pairs(uiWants) do if v < low then low = v end end
    UIParent:SetAlpha(low)
    Fade.CheckUIAway()
end

local dotsGone = false
function Fade.MapDotsGone() return dotsGone end

function Fade.MapDots(show)
    local map = _G.Minimap
    if type(map) ~= "table" or type(map.SetIconScale) ~= "function" then return end
    if show == not dotsGone then return end
    dotsGone = not show
    DUI.SafeCall(map.SetIconScale, map, show and Fade.MapIconScale() or 0)
end

function Fade.MapAway(name, on)
    on = on == true
    local follow = Fade.mapFollow
    if (mapAway[name] == true) == on then
        if follow then follow() end
        return
    end
    local map = _G.Minimap
    if type(map) ~= "table" then return end
    local before = next(mapAway) ~= nil
    mapAway[name] = on or nil
    if follow then
        follow()
        return
    end
    local now = next(mapAway) ~= nil
    if now and not before then
        local a = map:GetAlpha()
        mapAlphaBefore = type(a) == "number" and a or 1
        map:SetAlpha(0)
        Fade.MapDots(false)
    elseif before and not now then
        map:SetAlpha(mapAlphaBefore or 1)
        mapAlphaBefore = nil
        Fade.MapDots(true)
    end
end

-- Returns now, goal, fadedAlpha, opacity (nil for an unknown key).
function Fade.State(key)
    local e = entries[key]
    if not e then return nil end
    local _, alpha, _, _, opacity = Fade.Read(e)
    return e.now, e.to, alpha, opacity
end

local function plain(v) return type(v) == "number" and not isSecret(v) end

-- A frame's box in UIParent units, or nil if any part of it is unknown.
local function boxOf(f)
    -- The game refuses to measure a restricted frame (a nameplate's, at login)
    -- and reports it as an error, so those are skipped.
    if type(f.IsAnchoringRestricted) == "function" then
        local ok, restricted = pcall(f.IsAnchoringRestricted, f)
        if not ok or restricted == true then return nil end
    end
    local l, b, w, h = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
    local es, us = f:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not (plain(l) and plain(b) and plain(w) and plain(h) and plain(es) and plain(us)) or us <= 0 then return nil end
    local k = es / us
    return { l = l * k, b = b * k, w = w * k, h = h * k }
end

-- The ripple (with the reveal): the UI comes in from the middle of the screen,
-- where you stand, outward. An area starts its fade-in, and an outline its
-- trace, later the farther it sits from the middle, up to REVEAL_SPREAD at a
-- corner. Anything joining the reveal (the "LoginReveal" callback) times its
-- part by it. Nil when the frame isn't laid out.
function Fade.RippleDelay(f)
    local ok, box = pcall(boxOf, f)
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    if not (ok and box and plain(w) and plain(h)) or w <= 0 or h <= 0 then return nil end
    local dx, dy = box.l + box.w / 2 - w / 2, box.b + box.h / 2 - h / 2
    local far = math.sqrt(dx * dx + dy * dy) / math.sqrt(w * w + h * h) * 2
    return Fade.REVEAL_SPREAD * math.min(1, far)
end

-- An area's delay: its nearest shown frame's (at once if none is laid out).
local function areaDelay(e)
    local best
    for _, f in ipairs(e.list or {}) do
        local ok, shown = pcall(f.IsShown, f)
        local d = ok and shown == true and Fade.RippleDelay(f)
        if d and (not best or d < best) then best = d end
    end
    return best or 0
end

-- Login: everything that came in at 0 glides to where it belongs.
function Fade.StartIntro()
    if not loginPhase then return end
    loginPhase = false
    if not Fade.intro then return end
    Fade.intro = false
    local now = GetTime()
    -- With the reveal coming, an area set to fade shows for it first, then fades
    -- as usual. Without it, it starts faded.
    local ripple = Fade.RevealComing()
    local hold = ripple and Fade.REVEAL_SPREAD + 2 * Fade.REVEAL_TIME or nil
    for _, key in ipairs(order) do
        local e = entries[key]
        readFrames(e)
        local _, _, _, delay = Fade.Read(e)
        e.lastNear = hold and now + hold - delay or now - delay - 1
        e.introStart = nil
        aim(e, Fade.Goal(e, now), Fade.INTRO)
        if ripple then e.t = -areaDelay(e) end
    end
    driver:Show()
    Fade.Reveal()
end

-- For tests and anything that wants it finished: jump to the end.
function Fade.SkipIntro()
    Fade.StartIntro()
    for _, key in ipairs(order) do
        local e = entries[key]
        e.now, e.from, e.t = e.to, e.to, e.dur
        paint(e)
    end
    driver:Hide()
end

-- The login reveal. As the fade-in starts on a real login, the UI ripples out
-- from the middle of the screen (Fade.RippleDelay). The main frames' outlines
-- draw themselves in the accent as it reaches them (like the buttons' hover
-- trace, W.Trace), the fade-in brings their fill up underneath, each traced
-- edge settles into its own border, and then a warm light sweeps across them
-- left to right. Modules join through the "LoginReveal" callback (action
-- buttons light up in a wave, unit frames arrive, quests slide in), and a
-- welcome line shows. Runs on login and /reload, not on zone changes or in
-- combat (fight info comes first). The traces are Daylight UI's own frames on UIParent
-- laid over the shells, never anchored to them, so no protected frame is
-- touched and everything works from the first moment.

Fade.REVEAL_MAX = 14 -- max outlines (the biggest frames)
Fade.REVEAL_SPREAD = 0.65 -- the ripple: a frame in a screen corner starts this long after one in the middle
Fade.REVEAL_TIME = 0.52 -- each trace, then its settle, at the login's own pace like INTRO (SLOW + 30%)
Fade.REVEAL_MIN_W = 40 -- smaller shells (buttons, icons) don't trace
Fade.REVEAL_MIN_H = 14
Fade.REVEAL_SKIP = 0.05 -- nor a frame whose area stays faded below this

Fade.SWEEP = { spread = 0.4, band = 0.4, alpha = 0.45 } -- the light after the traces: left to right across the screen within spread seconds
Fade.WELCOME = { size = 26, y = 150, rise = 12, hold = 2.4 } -- the welcome line: display art, above the middle

local revealDue = false -- the UI just loaded, so the first world entry reveals
local overlays = {} -- reused, one per outline
Fade.revealOverlays = overlays

local function inside(a, p)
    return a.l >= p.l - 1 and a.b >= p.b - 1 and a.l + a.w <= p.l + p.w + 1 and a.b + a.h <= p.b + p.h + 1
end

-- How transparent a frame will be once the intro is done: its own alpha and
-- its parents', with an area's goal in place of the frame that area owns
-- (its alpha is still coming up). Shown at alpha 0 (the Cooldown Manager's
-- empty buff slots) or secret means 0, nothing to trace.
local function alphaOf(f, goals)
    local a = 1
    for _ = 1, 10 do
        if type(f) ~= "table" or f == UIParent then return a end
        if goals[f] then return a * goals[f] end
        local okA, own = pcall(f.GetAlpha, f)
        if not (okA and plain(own)) then return 0 end
        a = a * own
        local ok, parent = pcall(f.GetParent, f)
        f = ok and parent or nil
    end
    return a
end

-- Frames traced even though they draw no border of their own (chat with its
-- background off, the quest list without its box). Each source returns the
-- frame to outline (nil for none right now) and how far outside it (pad, in
-- UIParent units). Its outline just fades since there's nothing to settle into.
local extras = {}
function Fade.RevealAlso(source) extras[#extras + 1] = source end

-- The visible outlined shells worth tracing: biggest first, none inside
-- another picked one, at most REVEAL_MAX, then nearest the middle first
-- (box.delay is when its trace starts, from the ripple).
function Fade.RevealPicks()
    local goals = {}
    for _, key in ipairs(order) do
        local e = entries[key]
        for _, f in ipairs(e.list or {}) do goals[f] = math.max(goals[f] or 0, e.to or 1) end
    end
    local found = {}
    for s in DUI.Style.Shells() do
        local frame = s:GetParent()
        local o = s.opts or {}
        local ok, shown = pcall(s.IsVisible, s)
        if ok and shown == true and frame and not o.window and not o.noBorder and o.borderPx ~= 0
           and alphaOf(frame, goals) >= Fade.REVEAL_SKIP then
            local box = boxOf(frame)
            if box and box.w >= Fade.REVEAL_MIN_W and box.h >= Fade.REVEAL_MIN_H then
                box.frame = frame
                found[#found + 1] = box
            end
        end
    end
    for _, source in ipairs(extras) do
        local ok, frame, pad = DUI.SafeReturn(source)
        local okV, shown = false, nil
        if ok and type(frame) == "table" then okV, shown = pcall(frame.IsVisible, frame) end
        if okV and shown == true and alphaOf(frame, goals) >= Fade.REVEAL_SKIP then
            local okB, box = pcall(boxOf, frame)
            if okB and box and box.w >= Fade.REVEAL_MIN_W and box.h >= Fade.REVEAL_MIN_H then
                pad = plain(pad) and pad or 0
                box.l, box.b, box.w, box.h = box.l - pad, box.b - pad, box.w + 2 * pad, box.h + 2 * pad
                box.frame = frame
                found[#found + 1] = box
            end
        end
    end
    table.sort(found, function(a, b) return a.w * a.h > b.w * b.h end)
    local picks = {}
    for _, box in ipairs(found) do
        local nested = false
        for _, p in ipairs(picks) do
            if inside(box, p) then nested = true; break end
        end
        if not nested then picks[#picks + 1] = box end
        if #picks >= Fade.REVEAL_MAX then break end
    end
    for _, box in ipairs(picks) do box.delay = Fade.RippleDelay(box.frame) or 0 end
    table.sort(picks, function(a, b)
        if a.delay ~= b.delay then return a.delay < b.delay end
        return a.l < b.l
    end)
    return picks
end

local function overlay(i)
    local ov = overlays[i]
    if not ov then
        ov = CreateFrame("Frame", nil, UIParent)
        ov:EnableMouse(false)
        ov:Hide()
        overlays[i] = ov
    end
    return ov
end

-- Traces one outline in, then lets it settle into the border underneath.
local function traceOne(ov, box)
    local M, W = DUI.Motion, DUI.Widgets
    ov:ClearAllPoints()
    ov:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", box.l, box.b)
    ov:SetSize(box.w, box.h)
    local okS, strata = pcall(box.frame.GetFrameStrata, box.frame)
    local okL, level = pcall(box.frame.GetFrameLevel, box.frame)
    ov:SetFrameStrata(okS and type(strata) == "string" and strata or "MEDIUM")
    ov:SetFrameLevel(math.min(10000, (okL and plain(level) and level or 0) + 20))
    local px = DUI.Style.BorderPx(box.frame)
    local thick = DUI.Pixel.Px(ov, (plain(px) and px > 0) and px or 1)
    if ov.thick ~= thick then
        if ov.trace then
            for _, k in ipairs({ "top", "right", "left", "bottom" }) do ov.trace[k]:Hide() end
            for _, g in ipairs(ov.trace.gleams) do g:Hide() end
        end
        ov.trace, ov.thick = W.Trace(ov, 0, thick, "OVERLAY"), thick
    end
    local tr = ov.trace
    ov:SetAlpha(1)
    ov:Show()
    tr.Draw(0)
    M.Tween(tr, 0, 1, Fade.REVEAL_TIME, function(p) tr.Draw(p, true) end,
        function() M.AlphaTo(ov, 0, Fade.REVEAL_TIME, true) end)
end

-- Once the traces are in, a soft warm light runs across each traced frame
-- (Parts.SHINE, the glow the unit frames' fight light uses), left to right
-- across the screen. It's on its own frame so the outline settling under it
-- only fades that.
local function sweepOne(ov, box)
    local h = ov.shine
    if not h then
        h = CreateFrame("Frame", nil, UIParent)
        h:EnableMouse(false)
        h.light = h:CreateTexture(nil, "OVERLAY")
        h.light:SetTexture(DUI.MEDIA .. "glow.png")
        h.light:SetBlendMode("ADD")
        h.light:Hide()
        ov.shine = h
    end
    h:ClearAllPoints()
    h:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", box.l, box.b)
    h:SetSize(box.w, box.h)
    h:SetFrameStrata(ov:GetFrameStrata())
    h:SetFrameLevel(ov:GetFrameLevel())
    h:Show()
    local S, M = Fade.SWEEP, DUI.Motion
    local Parts = DUI.Win and DUI.Win.Parts
    h.light:SetHeight(box.h * 1.2)
    M.Sweep(h.light, h, { width = box.w * S.band, dur = M.SLOW + M.NORMAL, alpha = S.alpha,
        color = Parts and Parts.SHINE, inset = box.w * S.band * 0.25 })
end

-- The welcome line (on login and /reload, but not while the setup guide opens
-- for a new character): "Welcome back, <you>" with your name in the accent,
-- rising in above the middle, then drifting up and away like the level-up
-- showpiece. Takes no clicks.
local welcome, welcomeHolder

-- The line's own spot, with an unlock handle so a player with several monitors
-- can put it on their game screen. Unscaled, as the line always was.
Fade.WELCOME_MOVER = "welcome"
function Fade.WelcomeHolder()
    if welcomeHolder then return welcomeHolder end
    local W = Fade.WELCOME
    welcomeHolder = CreateFrame("Frame", "DaylightUIWelcomeHolder", UIParent)
    welcomeHolder:SetSize(600, W.size * 2)
    welcomeHolder:EnableMouse(false)
    DUI.Movers.Register(welcomeHolder, Fade.WELCOME_MOVER, "Welcome line",
        { "CENTER", nil, "CENTER", 0, W.y }, { scale = false })
    return welcomeHolder
end
DUI.On("Login", function() Fade.WelcomeHolder() end)

function Fade.Welcome()
    local W = Fade.WELCOME
    local M, Style = DUI.Motion, DUI.Style
    if not welcome then
        welcome = CreateFrame("Frame", nil, Fade.WelcomeHolder())
        welcome:EnableMouse(false)
        welcome:SetFrameStrata("HIGH")
        welcome:SetSize(600, W.size * 2)
        welcome.text = Style.Text(welcome, W.size, "CENTER")
        welcome.text:SetPoint("CENTER")
        -- At this size the drop shadow doubles the outline on the lower right
        -- and smudges the letters, so the outline alone frames them.
        welcome.text:SetShadowOffset(0, 0)
        Fade.welcome = welcome
    end
    local name = DUI.UnitName("player", "player")
    if type(name) ~= "string" or isSecret(name) then return end
    local coloured, on = Style.AccentText(name)
    if not on then
        local Parts = DUI.Win and DUI.Win.Parts
        coloured = Parts and Parts.Hex({ Style.Accent() }) .. name .. "|r" or name
    end
    welcome.text:SetText(DUI.L["Welcome back, %s"]:format(coloured))
    Style.InkText(welcome.text, "TEXT")
    local function at(p, a)
        welcome:ClearAllPoints()
        welcome:SetPoint("CENTER", welcomeHolder, "CENTER", 0, p)
        welcome:SetAlpha(a)
    end
    at(-W.rise, 0)
    welcome:Show()
    M.Tween("fade:welcome", 0, 1, M.SLOW, function(p) at(-W.rise * (1 - p), p) end, function()
        C_Timer.After(W.hold, function()
            M.Tween("fade:welcome", 0, 1, M.SLOW, function(p) at(W.rise * p, 1 - p) end,
                function() welcome:Hide() end)
        end)
    end)
end

-- Will the reveal play now? Once the UI has loaded (login or /reload), with
-- motion on and no fight going.
function Fade.RevealComing()
    return revealDue and motionOn() and not InCombatLockdown() and (DUI.Widgets and DUI.Widgets.Trace) ~= nil
end

-- Runs fn in secs seconds unless a fight has started by then (fight info first).
local function later(secs, fn)
    if secs <= 0 then fn() return end
    C_Timer.After(secs, function() if not InCombatLockdown() then fn() end end)
end

function Fade.Reveal()
    local coming = Fade.RevealComing()
    revealDue = false
    if not coming then return end
    local picks = Fade.RevealPicks()
    local last = 0
    for i, box in ipairs(picks) do
        last = math.max(last, box.delay)
        later(box.delay, function() traceOne(overlay(i), box) end)
    end
    local w = UIParent:GetWidth()
    local across = plain(w) and w > 0 and w or nil
    for i, box in ipairs(picks) do
        local x = across and math.max(0, math.min(1, (box.l + box.w / 2) / across)) or 0
        later(last + Fade.REVEAL_TIME + Fade.SWEEP.spread * x, function() sweepOne(overlay(i), box) end)
    end
    local guide = DUI.Installer and DUI.Installer.State
    if not (guide and guide() == nil) then Fade.Welcome() end
    DUI.Fire("LoginReveal")
end

DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function() Fade.fighting = true; Fade.Step() end)
DUI.RegisterEvent("PLAYER_REGEN_ENABLED", function() Fade.fighting = false; Fade.peaceAt = GetTime(); Fade.Step() end)
-- "Show with a target": back as soon as you pick one; the delay runs once it's gone.
-- An area set to Never with nothing capping or hushing it is shown whatever the
-- target (Fade.Goal's first answer), so when every area is like that (the
-- default) a new target has nothing to check before the next tick.
local function anyGoalMoves()
    if next(hushes) ~= nil then return true end
    for _, key in ipairs(order) do
        local e = entries[key]
        if e.cap or e.peeking or Fade.Read(e) ~= "never" then return true end
    end
    return false
end
DUI.RegisterEvent("PLAYER_TARGET_CHANGED", function()
    if anyGoalMoves() then Fade.Step() end
end)
-- The fade-in starts once the loading screen is gone and the game has stopped
-- stuttering (before that it plays out unseen, behind the loading screen or
-- in choppy frames while the world streams in). Any hitch restarts the count
-- of steady frames, and STEADY_CAP starts it anyway.
local settler = CreateFrame("Frame")
settler.steady, settler.waited = 0, 0
settler:Hide()
settler:SetScript("OnUpdate", function(self, dt)
    self.waited = self.waited + dt
    self.steady = dt > Fade.STEADY_DT and 0 or self.steady + dt
    if not loginPhase or self.steady >= Fade.STEADY or self.waited >= Fade.STEADY_CAP - Fade.INTRO_WAIT then
        self:Hide()
        Fade.StartIntro()
    end
end)
Fade.settler = settler

DUI.RegisterEvent("LOADING_SCREEN_DISABLED", function()
    C_Timer.After(Fade.INTRO_WAIT, function()
        if not loginPhase then return end
        settler.steady, settler.waited = 0, 0
        settler:Show()
    end)
end)
DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    if not worldAt then revealDue = true end
    worldAt = worldAt or GetTime()
    if Fade.CheckInstance() then Fade.Step() end
end)
DUI.RegisterEvent("ZONE_CHANGED_NEW_AREA", function() if Fade.CheckInstance() then Fade.Step() end end)
DUI.RegisterEvent("PLAYER_LOGIN", function() loginAt = GetTime(); Fade.CheckInstance() end)

if EventRegistry and EventRegistry.RegisterCallback then
    DUI.SafeCall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Enter",
          function() Fade.editMode = true; Fade.Step() end, Fade)
    DUI.SafeCall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Exit",
          function() Fade.editMode = false; Fade.Step() end, Fade)
end

-- Dragging the faded opacity slider shows the faded look, even where the area
-- is held at full (its options page is open), and releases it the moment the
-- mouse does. Only that slider: flashing the area away when picking a mode or
-- delay read as broken.
function Fade.Held()
    return type(IsMouseButtonDown) == "function" and IsMouseButtonDown("LeftButton") == true
end

DUI.RegisterEvent("GLOBAL_MOUSE_UP", function()
    local any = false
    for _, key in ipairs(order) do
        local e = entries[key]
        if e.peeking then e.peeking, any = nil, true end
    end
    if any then Fade.Step() end
end)

DUI.On("SettingChanged", function(scope, path)
    readGen = readGen + 1
    if type(path) ~= "string" then return end
    -- "Fades only in the open world": no preview, it applies at once.
    if scope == "general" and (path == "fadeOpenWorldOnly" or path:sub(1, 18) == "fadeOpenWorldParts") then Fade.Step(); return end
    if scope == "general" and path == "fadeOnFlight" then Fade.CheckFlight(); return end
    local any = false
    for _, key in ipairs(order) do
        local e = entries[key]
        if e.scope == scope and type(e.path) == "string"
           and (path == e.path or path:sub(1, #e.path + 1) == e.path .. ".") then
            if path == e.path .. ".alpha" and Fade.Held() then
                e.peeking = true
                any = true
            end
        end
    end
    if any then Fade.Step() end
end)

-- Settings and the options rows every area shares

-- A fresh default table for a module's Defaults.lua.
function Fade.Defaults(overrides)
    local t = { mode = Fade.DEFAULT.mode, alpha = Fade.DEFAULT.alpha,
                mouseover = Fade.DEFAULT.mouseover, target = Fade.DEFAULT.target, targetEnemy = Fade.DEFAULT.targetEnemy, delay = Fade.DEFAULT.delay, opacity = Fade.DEFAULT.opacity }
    for k, v in pairs(overrides or {}) do t[k] = v end
    return t
end

-- The single "Visible" option.
Fade.MODES = { never = "Always", ooc = "Fade out of combat", combat = "Fade in combat", always = "Fade until mouseover",
               float = "Only when something changes" }
Fade.MODE_ORDER = { "never", "ooc", "combat", "always", "float" }
Fade.MODE_DESC = "Fade out of combat: fades a while after a fight and comes back in one. Fade in combat: fades a while into a fight and comes back after. Fade until mouseover: stays faded until your mouse is over it. Only when something changes: gone out of a fight, back in one, and back for a moment when it changes (a buff gained or lost, your health, quest progress, XP)."
Fade.FIELDS = { "opacity", "mode", "alpha", "mouseover", "target", "targetEnemy", "delay" } -- the rows every area has, in order
Fade.CARD_LABEL = "Opacity & fade"

-- The Fade rows for the area whose settings live under prefix ("player.fade.").
-- extra: rows to append. disabled(get): the page's own reason to dim them all
-- (the tracker turned off). name: what the Fade page calls the area (else its
-- card's title, or its page's when the card is the plain one).
-- opts.noFloat: no "Only when something changes" (the area registers
-- float = false). Every row carries fadeArea so the Fade page can find them
-- (Fade.HubGroups).
-- opts.own: a switch giving the area a fade of its own (the XP bar's, apart
-- from its panel). It goes first, and the rows below it only count while it's on.
-- opts.noTarget: hides Show with a target and Only enemies, for an area that
-- only shows while you have a target anyway (the target frame).
-- opts.alsoFades(get): true when the area fades for a reason of its own even
-- with Visible on Always (a power bar at full), so its fade rows still count.
function Fade.Items(prefix, extra, disabled, name, opts)
    local noFloat = opts ~= nil and opts.noFloat == true
    local alsoFades = opts ~= nil and opts.alsoFades or nil
    local noTarget = opts ~= nil and opts.noTarget == true
    local own = opts ~= nil and opts.own or nil
    local function areaOff(get) return disabled ~= nil and disabled(get) == true end
    local function pageOff(get) return areaOff(get) or (own ~= nil and get(own.key) ~= true) end
    local function fades(get)
        local m = get(prefix .. "mode")
        return m == "ooc" or m == "combat" or m == "always" or (m == "float" and not noFloat)
            or (alsoFades ~= nil and alsoFades(get) == true)
    end
    local function off(get) return pageOff(get) or not fades(get) end
    local values, order = {}, {}
    for _, m in ipairs(Fade.MODE_ORDER) do
        if not (noFloat and m == "float") then values[m] = Fade.MODES[m]; order[#order + 1] = m end
    end
    local items = {
        { type = "slider", key = prefix .. "opacity", label = "Opacity", min = 0, max = 1, step = 0.05, unit = "%",
          desc = "How solid it is while shown, whatever the fade does. At 0 it never shows, even under the mouse or in a fight.", disabled = pageOff },
        { type = "dropdown", key = prefix .. "mode", label = "Visible", values = values, order = order,
          fallback = "never", desc = Fade.MODE_DESC, disabled = pageOff },
        { type = "slider", key = prefix .. "alpha", label = "Faded opacity", min = 0, max = 0.9, step = 0.05, unit = "%",
          desc = "How far it fades. At 0 it disappears fully. Never more than Opacity.", disabled = off },
        { type = "toggle", key = prefix .. "mouseover", label = "Show on mouseover",
          desc = "Comes back while your mouse is over it.", disabled = off },
        { type = "toggle", key = prefix .. "target", label = "Show with a target",
          desc = "Comes back while you have something targeted, and fades again after the delay once you clear it.", disabled = off },
        { type = "toggle", key = prefix .. "targetEnemy", label = "Only enemies",
          desc = "Show with a target only for something you can attack: talking to a quest giver or a vendor leaves it faded.",
          disabled = function(get) return off(get) or get(prefix .. "target") ~= true end },
        { type = "slider", key = prefix .. "delay", label = "Delay", min = 0, max = 30, step = 0.5,
          desc = "How long it waits before it fades, in seconds: after a fight ends, once a fight starts, after your mouse leaves it, after you clear your target, or after a change it shows.", disabled = off },
    }
    if noTarget then
        local function never() return true end
        items[5].hidden, items[6].hidden = never, never
    end
    local area = { prefix = prefix, name = name, base = {}, extras = {}, areaOff = areaOff }
    for i, field in ipairs(Fade.FIELDS) do
        items[i].fadeArea = area
        area.base[field] = items[i]
    end
    -- In a fade group its own rows give way to a line saying where its fade is
    -- set. The area's scope is known once the Fade page has read it (Login).
    local path = prefix:sub(1, -2)
    local function groupNow()
        if area.scope == nil then return nil end
        -- With its own fade switched off it follows its panel, not the group.
        if own and own.groupAlone ~= true and DUI:Get(area.scope, own.key) ~= true then return nil end
        return Fade.GroupOf(area.scope, path)
    end
    for i = 1, #Fade.FIELDS do
        local hide = items[i].hidden
        items[i].hidden = function(get) return groupNow() ~= nil or (hide ~= nil and hide(get) == true) end
    end
    local note = { type = "text", groupNote = true, fadeArea = area,
        label = function()
            local g = groupNow()
            return string.format(DUI.L["Fades with the %s group. Set its fade on %s."], g and tostring(g.name) or "",
                DUI.Options.Where("fade") or DUI.L["Fade"])
        end,
        hidden = function() return groupNow() == nil end }
    area.note = note
    if own then
        if not own.disabled then own.disabled = areaOff end
        own.fadeArea = area
        area.own = own
    end
    for _, item in ipairs(extra or {}) do
        if disabled and not item.disabled then item.disabled = pageOff end
        item.fadeArea = area
        area.extras[#area.extras + 1] = item
        items[#items + 1] = item
    end
    -- The group line opens the section, under the switch that gives it its own fade.
    table.insert(items, 1, note)
    if own then table.insert(items, 1, own) end
    return items
end

function Fade.Card(prefix, extra, disabled, name, opts)
    return { label = Fade.CARD_LABEL, desc = "How solid it is, when it fades and how far. Unlocked, in test mode or with this page open, it shows at its opacity.",
             items = Fade.Items(prefix, extra, disabled, name, opts) }
end

-- The Fade page (General > Fade): every area's rows in one place, a card per
-- module with a picker for its areas. Its rows are copies that read and write
-- the area's own settings, so a change shows on both pages.

Fade.HUB_PAGE = "fade"
local hubCards = {} -- module cards, each { areas, chosen = the player's pick, Pick() }
local hubSeen, hubAt = {}, nil -- the picked areas' "scope:path", worked out once per check

local function refreshPanel()
    local P = DUI.OptionsPanel
    if P and P.IsShown() then P.Refresh() end
end

-- The area each card has picked shows at its opacity while the Fade page is
-- open, as it does with its own page open.
function Fade.HubShows(e)
    if hubAt ~= tick then
        hubAt = tick
        wipe(hubSeen)
        for _, card in ipairs(hubCards) do
            local a = card.Pick()
            hubSeen[a.scope .. ":" .. a.prefix] = true
        end
        -- The group the Fade groups card has picked shows too.
        local g = Fade.PickedGroup()
        if g and type(g.members) == "table" then
            for id, on in pairs(g.members) do
                if on == true then hubSeen[id .. "."] = true end
            end
        end
    end
    return type(e.path) == "string" and hubSeen[tostring(e.scope) .. ":" .. e.path .. "."] == true
end

-- Its own page disables it: raid frames off, the bag bar hidden, the game's
-- tracker while the Quests module's runs.
local function areaOff(a)
    if a.areaOff then return a.areaOff(a.get) == true end
    local off = a.base.opacity.disabled
    return off ~= nil and off(a.get) == true
end

-- A copy of src (an area's row) reading and writing area()'s settings at the
-- same spot. area is a function so the base rows follow the pick.
local function sharedRow(src, area)
    local item = {}
    for k, v in pairs(src) do item[k] = v end
    item.key, item.fadeArea = nil, nil
    item.noSearch = true -- search finds the area's own row
    if src.field == "mode" then
        item.values, item.order = nil, nil
        item.choices = function() local own = area().base.mode return own.values, own.order end
    end
    local function keyOf() local a = area() return a, a.base[src.field] and a.base[src.field].key or src.key end
    if src.key then
        item.get = function() local a, key = keyOf() return DUI:Get(a.scope, key) end
        item.set = function(v) local a, key = keyOf() DUI:Set(a.scope, key, v) end
        item.default = function() local a, key = keyOf() return DUI.DB.GetPath(a.defaults, key) end
    end
    item.disabled = function()
        local a = area()
        local own = src.field and a.base[src.field] or src
        return own.disabled ~= nil and own.disabled(a.get) == true
    end
    -- The picked area's own rule (the chat hides its base rows except Opacity).
    item.hidden = function()
        local a = area()
        local own = src.field and a.base[src.field] or src
        -- A row in a picker card (a bar on Action bars › Bars) uses its own rule, not the pick's.
        local hide = own.inPick and own.baseHidden or (not own.inPick and own.hidden) or nil
        return hide ~= nil and hide(a.get) == true
    end
    return item
end

-- Every area the loaded modules' pages show (Fade.Items' rows), one card per
-- module in window order. Called once the modules' pages exist (Login).
function Fade.HubGroups()
    local groups, seen = {}, {}
    for i = #hubCards, 1, -1 do hubCards[i] = nil end
    wipe(partOf)
    partGen = partGen + 1
    local Options = DUI.Options
    for _, section in ipairs(Options.Sections()) do
        local card = { areas = {} }
        for _, page in ipairs(Options.FadePages(section.id)) do
            for _, group in ipairs(page.scope ~= "general" and page.groups or {}) do
                for _, item in ipairs(group.items) do
                    local a = item.fadeArea
                    if a and not seen[a] then
                        seen[a] = true
                        a.scope, a.page, a.defaults = page.scope, page, page.defaults or {}
                        a.get = function(key) return DUI:Get(a.scope, key) end
                        a.label = a.name or (group.label ~= Fade.CARD_LABEL and group.label) or page.label
                        a.id = a.scope .. ":" .. a.prefix
                        partOf[a.id] = section.id
                        card.areas[#card.areas + 1] = a
                    end
                end
            end
        end
        if #card.areas > 0 then
            -- Until the player picks, the first area in use.
            local function pick()
                if card.chosen then return card.chosen end
                for _, a in ipairs(card.areas) do
                    if not areaOff(a) then return a end
                end
                return card.areas[1]
            end
            card.Pick = pick
            card.label = section.label
            -- Areas that are off are left out, except the current pick.
            local function choices()
                local values, order, current = {}, {}, pick()
                for _, a in ipairs(card.areas) do
                    if a == current or not areaOff(a) then
                        values[a.id] = a.label; order[#order + 1] = a.id
                    end
                end
                return values, order
            end
            local items = {
                { type = "dropdown", label = "Settings for", noSearch = true,
                  desc = "Which part's fade the rows below set.",
                  choices = choices,
                  get = function() return pick().id end,
                  set = function(id)
                      for _, a in ipairs(card.areas) do if a.id == id then card.chosen = a end end
                      hubAt = nil
                      Fade.Step()
                      refreshPanel()
                  end,
                  hidden = function() return #card.areas < 2 end },
            }
            -- An area's own-fade switch sits above the rows it opens.
            for _, a in ipairs(card.areas) do
                if a.own then
                    local row = sharedRow(a.own, function() return a end)
                    row.hidden = function() return pick() ~= a end
                    items[#items + 1] = row
                end
            end
            -- In a fade group: the line saying where its fade is set, in place of the rows.
            for _, a in ipairs(card.areas) do
                if a.note then
                    local row = sharedRow(a.note, function() return a end)
                    row.hidden = function() return pick() ~= a or a.note.hidden(a.get) == true end
                    items[#items + 1] = row
                end
            end
            for _, field in ipairs(Fade.FIELDS) do
                local src = {}
                for k, v in pairs(card.areas[1].base[field]) do src[k] = v end
                src.field = field
                items[#items + 1] = sharedRow(src, pick)
            end
            -- Extras (Only at full health, the chat's idle fade) only show while their area is picked.
            for _, a in ipairs(card.areas) do
                for _, src in ipairs(a.extras) do
                    local row = sharedRow(src, function() return a end)
                    local own = row.hidden
                    row.hidden = function() return pick() ~= a or (own ~= nil and own() == true) end
                    items[#items + 1] = row
                end
            end
            -- The open-world switch covers every area on the card, whichever is picked.
            local part = section.id
            card.part = part
            items[#items + 1] = { type = "toggle", label = "Fade only in the open world", noSearch = true,
                desc = "In dungeons, raids, battlegrounds and arenas, every part of this card set to fade stays shown, as if its fade were Never. It fades again once you're back outside. The switch under Everywhere sets every card at once.",
                get = function() return openWorldOnly(part) end,
                set = function(v) Fade.SetOpenWorldOnly(part, v == true) end,
                default = function() return false end }
            hubCards[#hubCards + 1] = card
            groups[#groups + 1] = { label = section.label, items = items }
        end
    end
    return groups
end

-- One card's open-world pick, kept apart from the switch for everything.
function Fade.SetOpenWorldOnly(part, on)
    local t = {}
    local saved = DUI:Get("general", "fadeOpenWorldParts")
    if type(saved) == "table" then for k, v in pairs(saved) do t[k] = v end end
    t[part] = on == true
    DUI:Set("general", "fadeOpenWorldParts", t)
end

-- The switch under Everywhere: on only while every card is.
function Fade.AllOpenWorldOnly()
    if #hubCards == 0 then return openWorldOnly(nil) end
    for _, card in ipairs(hubCards) do
        if not openWorldOnly(card.part) then return false end
    end
    return true
end

-- Sets it for everything, dropping each card's own pick.
function Fade.SetAllOpenWorldOnly(on)
    DUI:Set("general", "fadeOpenWorldParts", {})
    DUI:Set("general", "fadeOpenWorldOnly", on == true)
end

-- Reset page on the Fade page resets every area's fade, not just the picked ones.
function Fade.ResetAll()
    DUI:Set("general", "fadeOpenWorldParts", {})
    DUI:Set("general", "fadeGroups", {})
    local Options = DUI.Options
    for _, card in ipairs(hubCards) do
        for _, a in ipairs(card.areas) do
            for _, field in ipairs(Fade.FIELDS) do Options.ResetItem(a.page, a.base[field]) end
            for _, item in ipairs(a.extras) do Options.ResetItem(a.page, item) end
            if a.own then Options.ResetItem(a.page, a.own) end
        end
    end
end

-- Fade groups card (the top of General > Fade). Parts in a group share the
-- group's fade (Fade.Settings) and come back together (Fade.Step's group pass).
-- The card lists the groups with their parts as chips; the rows under it set
-- the picked group's fade.

local pickedId -- the group the card's rows set (nil or gone: the first)

function Fade.PickedGroup()
    local list = savedGroups()
    if type(list) ~= "table" then return nil end
    local first
    for _, g in ipairs(list) do
        if type(g) == "table" then
            if g.id == pickedId then return g end
            first = first or g
        end
    end
    return first
end

function Fade.PickGroup(id)
    pickedId = id
    hubAt = nil
    Fade.Step()
    refreshPanel()
end

local function writeGroups(list)
    DUI:Set("general", "fadeGroups", list)
end

-- A new, empty group named name; it's picked. Returns its id.
function Fade.NewGroup(name)
    local list, top = copyGroups(), 0
    for _, g in ipairs(list) do
        if type(g.id) == "number" and g.id > top then top = g.id end
    end
    list[#list + 1] = { id = top + 1, name = tostring(name), members = {} }
    pickedId = top + 1
    writeGroups(list)
    return top + 1
end

-- An area ("scope:path") joins a group, leaving any other. The first to join
-- an empty group lends it its own fade, so nothing jumps.
function Fade.JoinGroup(gid, id)
    local list = copyGroups()
    for _, g in ipairs(list) do
        if type(g.members) == "table" then g.members[id] = nil end
    end
    for _, g in ipairs(list) do
        if g.id == gid then
            g.members = type(g.members) == "table" and g.members or {}
            if type(g.fade) ~= "table" then
                local scope, path = id:match("^([^:]+):(.+)$")
                local own = scope and DUI:Get(scope, path) or nil
                local fade = {}
                for _, field in ipairs(Fade.FIELDS) do
                    local v
                    if type(own) == "table" then v = own[field] end
                    if v == nil then v = Fade.DEFAULT[field] end
                    fade[field] = v
                end
                g.fade = fade
            end
            g.members[id] = true
        end
    end
    writeGroups(list)
end

-- Out of the group: the area reads its own fade again, untouched meanwhile.
function Fade.LeaveGroup(gid, id)
    local list = copyGroups()
    for _, g in ipairs(list) do
        if g.id == gid and type(g.members) == "table" then g.members[id] = nil end
    end
    writeGroups(list)
end

function Fade.RenameGroup(gid, name)
    local list = copyGroups()
    for _, g in ipairs(list) do
        if g.id == gid then g.name = tostring(name) end
    end
    writeGroups(list)
end

function Fade.DeleteGroup(gid)
    local list, out = copyGroups(), {}
    for _, g in ipairs(list) do
        if g.id ~= gid then out[#out + 1] = g end
    end
    writeGroups(out)
end

local function areaId(a) return a.scope .. ":" .. a.prefix:sub(1, -2) end

-- Switched off on its page (raid frames off, the bag bar hidden) or its own
-- fade switched off (the XP bar following the panel).
local function usable(a)
    if areaOff(a) then return false end
    -- An area whose own switch is off fades with its parent, so it can't join a
    -- group, unless joining one is how it leaves that parent (own.groupAlone).
    if a.own and a.own.groupAlone ~= true and a.get(a.own.key) ~= true then return false end
    return true
end

-- Every area the Fade page shows, by id, with its place on the page.
local function hubAreas()
    local byId, place = {}, {}
    for _, card in ipairs(hubCards) do
        for _, a in ipairs(card.areas) do
            local id = areaId(a)
            if not byId[id] then byId[id] = a; place[id] = #place + 1; place[#place + 1] = id end
        end
    end
    return byId, place
end

-- The + Add menu: each module's areas under its title, a tick on each member.
-- An area in another group says which; picking it moves it here.
function Fade.AddMenu(gid)
    local keys, values, titles = {}, {}, {}
    local g = Fade.GroupById(gid)
    local members = g and type(g.members) == "table" and g.members or {}
    local inGroup = {}
    local list = savedGroups()
    for _, other in ipairs(type(list) == "table" and list or {}) do
        if type(other) == "table" and other.id ~= gid and type(other.members) == "table" then
            for id, on in pairs(other.members) do if on == true then inGroup[id] = other.name end end
        end
    end
    local label = DUI.Win and DUI.Win.Parts and DUI.Win.Parts.Hex(DUI.Style.INK.LABEL) or ""
    for i, card in ipairs(hubCards) do
        local titled = false
        for _, a in ipairs(card.areas) do
            local id = areaId(a)
            if members[id] or usable(a) then
                if not titled then
                    local t = "title:" .. i
                    keys[#keys + 1], values[t], titles[t] = t, card.label, true
                    titled = true
                end
                keys[#keys + 1] = id
                local text = DUI.Options.Text(a.label)
                if inGroup[id] then text = text .. "  " .. label .. tostring(inGroup[id]) .. "|r" end
                values[id] = text
            end
        end
    end
    return keys, values, {
        titles = titles, keepOpen = true,
        checked = function(k)
            local cur = Fade.GroupById(gid)
            return cur ~= nil and type(cur.members) == "table" and cur.members[k] == true
        end,
    }
end

local function openAdd(owner, gid)
    local W = DUI.Widgets
    local keys, values, opts = Fade.AddMenu(gid)
    W.OpenMenu(owner, keys, values, nil, function(k)
        if opts.checked(k) then Fade.LeaveGroup(gid, k) else Fade.JoinGroup(gid, k) end
    end, 240, opts)
end

local function openRowMenu(owner, gid)
    local W, L = DUI.Widgets, DUI.L
    W.OpenMenu(owner, { "rename", "delete" }, { rename = L["Rename"], delete = DELETE or L["Delete"] }, nil, function(k)
        local g = Fade.GroupById(gid)
        if not g then return end
        if k == "rename" then
            W.Prompt(string.format(L["Rename %s:"], tostring(g.name)), tostring(g.name), function(v) Fade.RenameGroup(gid, v) end)
        else
            Fade.DeleteGroup(gid)
        end
    end, 160, { atCursor = true, confirm = { delete = true } })
end

Fade.GROUP_NAME_H = 26 -- a group's name line
Fade.GROUP_ROW_GAP = 4 -- between wrapped lines of chips
Fade.GROUP_PAD = 8 -- under a group's chips

local function buildGroupLine(parent)
    local W, C, Style = DUI.Widgets, DUI.Widgets.COLORS, DUI.Style
    local line = CreateFrame("Button", nil, parent)
    line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    line.sep = line:CreateTexture(nil, "BORDER")
    line.sep:SetTexture("Interface\\Buttons\\WHITE8X8")
    line.sep:SetHeight(1)
    line.sep:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 0)
    line.sep:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, 0)
    W.Tint(line.sep, C.line)
    line.name = W.Font(line, W.BODY, Style.SIZE.body, C.value, "LEFT")
    line.name:SetPoint("TOPLEFT", line, "TOPLEFT", 0, -6)
    line.mode = W.Font(line, W.BODY, Style.SIZE.small, C.text, "RIGHT")
    line.mode:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, -7)
    line.chips = {}
    line.add = W.Chip(line, DUI.L["+ Add"])
    local paint = line.add.Paint
    function line.add.Paint()
        paint()
        if (line.add.fill or 0) <= 0.5 then W.TextAccent(line.add.text) end
    end
    line.add.Paint()
    line.add:SetScript("OnClick", function(self) openAdd(self, line.gid) end)
    line:SetScript("OnClick", function(self, button)
        if button == "RightButton" then openRowMenu(self, self.gid) else Fade.PickGroup(self.gid) end
    end)
    line:SetScript("OnEnter", function(self)
        W.Tooltip(self, tostring(self.groupName or ""), DUI.L["Click to set its fade. Right-click to rename or delete."])
    end)
    line:SetScript("OnLeave", function() W.HideTooltip() end)
    return line
end

local function chipFor(line, i)
    local W = DUI.Widgets
    local b = line.chips[i]
    if not b then
        b = W.Chip(line)
        b:SetScript("OnClick", function(self) openAdd(self, line.gid) end)
        line.chips[i] = b
    end
    return b
end

-- Lays the group list out and returns its height (asked both to measure the
-- row and to fill it, so it does both).
local function layoutGroups(row)
    local W, Style, M = DUI.Widgets, DUI.Style, DUI.Motion
    local width = (row:GetWidth() or 0) - 2 * W.PAD
    if type(width) ~= "number" or width < 100 then width = 600 end
    local list = savedGroups()
    list = type(list) == "table" and list or {}
    local picked = Fade.PickedGroup()
    local names, place = hubAreas()
    local y = 0
    local n = 0
    for _, g in ipairs(list) do
        if type(g) == "table" then
            n = n + 1
            local line = row.lines[n]
            if not line then
                line = buildGroupLine(row)
                row.lines[n] = line
            end
            local fresh = not line:IsShown()
            line.gid, line.groupName = g.id, g.name
            line.name:SetText(tostring(g.name or ""))
            local isPicked = picked ~= nil and picked.id == g.id
            if isPicked then W.TextAccent(line.name) else W.TextColor(line.name, Style.INK.VALUE) end
            W.Stripe(line, isPicked)
            local mode = type(g.fade) == "table" and g.fade.mode or nil
            line.mode:SetText(mode and DUI.Options.Text(Fade.MODES[mode] or Fade.MODES.never) or "")
            W.TextAccent(line.mode)
            -- Members whose module is loaded, in Fade page order.
            local ids = {}
            for id, on in pairs(type(g.members) == "table" and g.members or {}) do
                if on == true and names[id] then ids[#ids + 1] = id end
            end
            table.sort(ids, function(a, b) return place[a] < place[b] end)
            local x, cy = 0, -Fade.GROUP_NAME_H
            local function place(b)
                b.FitWidth()
                local w = b:GetWidth() or 0
                if x > 0 and x + w > width then
                    x, cy = 0, cy - W.CHIP_HEIGHT - Fade.GROUP_ROW_GAP
                end
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", line, "TOPLEFT", x, cy)
                x = x + w + W.CHIP_GAP
            end
            for i, id in ipairs(ids) do
                local b = chipFor(line, i)
                local was = b:IsShown()
                b.text:SetText(DUI.Options.Text(names[id].label))
                b.SetOn(false)
                b:Show()
                place(b)
                if not was and row.drawn and M then M.Fade(b, 0, 1, M.FAST) end
            end
            for i = #ids + 1, #line.chips do line.chips[i]:Hide() end
            line.chipCount = #ids
            place(line.add)
            local h = -cy + W.CHIP_HEIGHT + Fade.GROUP_PAD
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", row, "TOPLEFT", W.PAD, -y)
            line:SetPoint("TOPRIGHT", row, "TOPRIGHT", -W.PAD, -y)
            line:SetHeight(h)
            line:Show()
            if fresh and row.drawn and M then M.Fade(line, 0, 1, M.FAST) end
            y = y + h
        end
    end
    for i = n + 1, #row.lines do row.lines[i]:Hide() end
    row.empty:SetShown(n == 0)
    if n == 0 then
        row.empty:ClearAllPoints()
        row.empty:SetPoint("TOPLEFT", row, "TOPLEFT", W.PAD, -6)
        y = 26
    end
    row.add:ClearAllPoints()
    row.add:SetPoint("TOPLEFT", row, "TOPLEFT", W.PAD, -y - 4)
    row.drawn = true
    return y + 30
end

local function groupList()
    return {
        type = "custom", label = "Fade groups",
        build = function(row)
            local W, Style = DUI.Widgets, DUI.Style
            row.lines = {}
            row.empty = W.Font(row, W.BODY, Style.SIZE.body, W.COLORS.text, "LEFT")
            W.TextColor(row.empty, Style.INK.LABEL)
            row.empty:SetText(DUI.L["No fade groups yet."])
            row.add = W.Link(row)
            row.add.SetLabel(DUI.L["+ New group"])
            row.add:SetScript("OnClick", function()
                W.Prompt(DUI.L["A name for the new fade group:"], "", function(name)
                    if type(name) == "string" and name ~= "" then Fade.NewGroup(name) end
                end)
            end)
        end,
        update = function(row) layoutGroups(row) end,
        height = function(row) return layoutGroups(row) end,
    }
end

-- The picked group's fade: the same rows every area has, reading and writing
-- the group. Float is offered only while every member can float.
local function groupRows()
    local prefix = "fadeGroup."
    local rows = {}
    local function value(field)
        local g = Fade.PickedGroup()
        local f = g and type(g.fade) == "table" and g.fade or nil
        local v = f and f[field]
        if v == nil then v = Fade.DEFAULT[field] end
        return v
    end
    local function get(key) return value(key:sub(#prefix + 1)) end
    for _, item in ipairs(Fade.Items(prefix)) do
        if not item.groupNote and type(item.key) == "string" then
            local field = item.key:sub(#prefix + 1)
            local row = {}
            for k, v in pairs(item) do row[k] = v end
            row.key, row.fadeArea = nil, nil
            row.noSearch = true
            row.get = function() return value(field) end
            row.set = function(v)
                local g = Fade.PickedGroup()
                if g then Fade.SetGroupField(g.id, field, v) end
            end
            row.default = function() return Fade.DEFAULT[field] end
            local dis, hide = item.disabled, item.hidden
            row.disabled = function() return dis ~= nil and dis(get) == true end
            row.hidden = function()
                local g = Fade.PickedGroup()
                if not (g and type(g.fade) == "table") then return true end
                return hide ~= nil and hide(get) == true
            end
            if field == "mode" then
                local values, modes = item.values, item.order
                row.values, row.order = nil, nil
                row.choices = function()
                    local g = Fade.PickedGroup()
                    local can = true
                    for _, key in ipairs(order) do
                        local e = entries[key]
                        local id = e and idOf(e)
                        if id and g and type(g.members) == "table" and g.members[id] and e.float == false then can = false end
                    end
                    if can then return values, modes end
                    local v, o = {}, {}
                    for _, k in ipairs(modes) do
                        if k ~= "float" then v[k] = values[k]; o[#o + 1] = k end
                    end
                    return v, o
                end
            end
            rows[#rows + 1] = row
        end
    end
    return rows
end

function Fade.GroupsCard()
    local items = { groupList() }
    for _, row in ipairs(groupRows()) do items[#items + 1] = row end
    return { label = "Fade groups", wide = true,
             desc = "Parts in a group share one fade and come back together: hover one bar and every bar in its group shows. Pick a group to set its fade below.",
             items = items }
end
