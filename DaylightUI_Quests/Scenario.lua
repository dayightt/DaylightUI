-- The dungeon at the top of the tracker, on retail: bosses, a Mythic+ key's timer,
-- affixes, deaths and enemy forces, a delve's lives and powers, and the stages of
-- any other scenario. The game shows these in its own tracker, which this one
-- replaces, so they are read here and drawn as the list's first section. On
-- Forever nothing in this file runs.
--
-- S.Read turns the game's answers into plain data, S.Layout turns that into
-- blocks for the list, and the rest paints them and answers the mouse. The
-- clock is never part of a block: it moves every second, and a block that
-- changed would lay the whole list out again.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L
local Style = DUI.Style
local secret = DUI.IsSecret
local Layout, Look, Rows = ns.Layout, ns.Look, ns.Rows

local S = {}
ns.Scenario = S

S.ON = DUI.IS_RETAIL == true

S.CLOCK = 25                    -- the time left in a key, the biggest text of the list
S.BAR_Y = 37                    -- the time bar, below the clock
S.MARKS = { { 0.2, "+2" }, { 0.4, "+3" } }   -- share of the dungeon's own time that must be left for each upgrade
-- Challenger's Peril adds 90 seconds to the clock but not to the dungeon's own time.
S.PERIL, S.PERIL_TIME = 152, 90
S.RUN_H, S.WAVE_H = 63, 52      -- a key with its marks, a Proving Grounds wave without
S.AFFIX, S.AFFIX_STEP = 16, 19
S.STRIP_H = 22                  -- a delve's lives and powers
S.LIFE, S.LIFE_STEP, S.LIVES_MAX = 11, 15, 5
S.GOAL_X = 18
S.GOAL_STEP = 2                 -- between two bosses, over the text's own height
S.NUB = 5
S.CORE = 3                      -- the hole in a bonus boss's diamond
S.NEXT = 0.2                    -- where along the accent the next boss's diamond takes its color
S.FINE_W = 48                   -- room on the right for "100.00%"
S.SAME_RUN = 30                 -- seconds two looks may disagree on when a key began
S.PULL_ALPHA, S.PULL_LIGHT = 0.42, 0.65   -- the pull's part of the forces bar: the accent, this far toward white
S.WIDGET_SETS = { 514, 252 }    -- the game's own numbers for the pieces above and below a scenario's goals

local BLACK_SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"

-- Ask the game something. A call this client lacks answers nothing; one that fails
-- is reported and answers nothing, so one bad answer never takes the list down.
local got, count = {}, 0
local function keep(...)
    count = select("#", ...)
    for i = 1, count do got[i] = (select(i, ...)) end
end
local function ask(fn, ...) keep(fn(...)) end
local function call(fn, ...)
    if type(fn) ~= "function" then return end
    count = 0
    DUI.SafeCall(ask, fn, ...)
    return unpack(got, 1, count)
end
S.Call = call
local function api(t, name) return type(t) == "table" and t[name] or nil end
local function num(v) return type(v) == "number" and not secret(v) and v or nil end
local function str(v) return type(v) == "string" and not secret(v) and v ~= "" and v or nil end
local function yes(v) return not secret(v) and v == true end
local function list(v) return type(v) == "table" and not secret(v) and v or {} end
-- The game's own word, or Daylight UI's when this client has none by that name.
local function word(name, fallback) return str(_G[name]) or fallback end

-- What is counting down now: ends[key] = the moment it runs out. The run's own
-- clock is asked again every second (S.TimeLeft), since each death takes time off.
S.ends = {}

-- ---------------------------------------------------------------------
-- Reading the game
-- ---------------------------------------------------------------------

local function kindOf(kind)
    if kind == nil then return "scenario" end
    if kind == LE_SCENARIO_TYPE_CHALLENGE_MODE then return "key" end
    if kind == LE_SCENARIO_TYPE_USE_DUNGEON_DISPLAY then return "dungeon" end
    if kind == LE_SCENARIO_TYPE_PROVING_GROUNDS then return "proving" end
    return "scenario"
end

-- The fuller key timer: how long each upgrade lasts, boss times, decimals, the pull.
function S.More() return S.ON and DUI:Get("Quests", "keyDetails") == true end

-- Enemy forces to two decimals. The game's percent is whole; the raw count behind it
-- comes only as text ("232%"), and is believed only while both say the same.
local function fine(c, have, need)
    local raw = str(c.quantityString)
    raw = raw and tonumber((raw:gsub("%%", ""):gsub(",", ".")))
    if not (raw and need > 0) then return nil end
    local pct = math.min(100, raw / need * 100)
    if math.abs(pct - math.min(100, have)) > 1 then return nil end
    return math.floor(pct * 100 + 0.5) / 100
end

-- One goal as the list's objectives are: { index, text, kind, have, need, pct, done }.
local function goal(i, c)
    local text = type(c) == "table" and str(c.description)
    if not text then return nil end
    local o = { index = i, text = text, kind = "text", done = yes(c.completed), failed = yes(c.failed) or nil }
    local have, need = num(c.quantity) or 0, num(c.totalQuantity) or 0
    if yes(c.isWeightedProgress) then
        o.kind = "bar"
        o.pct = o.done and 100 or math.max(0, math.min(100, math.floor(have + 0.5)))
        o.exact = o.done and 100 or fine(c, have, need)
        o.total = need > 0 and need or nil
    elseif not yes(c.isFormatted) and need > 0 then
        o.kind, o.have, o.need = "count", have, need
    end
    local length, gone = num(c.duration) or 0, num(c.elapsed) or 0
    if length > 0 and gone <= length and not o.done and not o.failed then o.left = length - gone end
    return o
end

local function goals(count, read)
    local out = {}
    for i = 1, num(count) or 0 do
        local o = goal(i, read(i))
        if o then out[#out + 1] = o end
    end
    return out
end

-- The running timer: a key's, or a Proving Grounds wave's.
local function timer()
    local types = api(Enum, "WorldElapsedTimerTypes") or {}
    for _, id in ipairs({ call(GetWorldElapsedTimers) }) do
        local _, gone, kind = call(GetWorldElapsedTime, id)
        if type(gone) ~= "nil" and num(kind) then
            if kind == types.ChallengeMode then return id, "key" end
            if kind == types.ProvingGround then return id, "wave" end
        end
    end
end

local function readKey(id)
    local C = C_ChallengeMode
    local map = num(call(api(C, "GetActiveChallengeMapID")))
    local _, _, limit = call(api(C, "GetMapUIInfo"), map or 0)
    limit = num(limit)
    if not (map and limit and limit > 0) then return nil end
    local level, affixes, charged = call(api(C, "GetActiveKeystoneInfo"))
    local deaths, lost = call(api(C, "GetDeathCount"))
    local run = { timer = id, map = map, limit = limit, level = num(level) or 0, affixes = {},
                  depleted = charged == false or nil, deaths = num(deaths) or 0, lost = num(lost) or 0 }
    for _, a in ipairs(list(affixes)) do
        if num(a) then run.affixes[#run.affixes + 1] = a end
        if num(a) == S.PERIL and limit > S.PERIL_TIME then run.extra = S.PERIL_TIME end
    end
    return run
end

-- The seconds that must be left on a run for an upgrade.
function S.MarkAt(run, share)
    return math.floor(share * (run.limit - (run.extra or 0)) + 0.5)
end

local function readWave(id)
    local medal, wave, waves, length = call(api(C_Scenario, "GetProvingGroundsInfo"))
    length = num(length)
    if not (length and length > 0) then return nil end
    return { timer = id, limit = length, wave = num(wave) or 0, waves = num(waves) or 0,
             endless = (num(medal) or 0) >= 4 or nil, score = S.score }
end

-- Seconds since a run began, deaths' lost time counted in, or nil when its timer is
-- gone. A time the game hides is counted on from the last one it told.
function S.Gone(run)
    local _, gone = call(GetWorldElapsedTime, run.timer)
    if type(gone) == "nil" then return nil end
    local lost = run.lost or 0
    if num(gone) then
        S.began = GetTime() - gone + lost
        return gone
    end
    return S.began and GetTime() - S.began + lost or nil
end

-- Seconds left on a run: 0 once it's over, or below 0 with past.
function S.TimeLeft(run, past)
    local gone = S.Gone(run)
    local left = gone and run.limit - math.floor(gone)
    return left and (past and left or math.max(0, left)) or nil
end

-- When each boss of this key died: splits = { map, level, start, times = { [goal] = seconds } },
-- kept with the character so a reload has them. Only a boss seen alive gets a time.
S.seen = {}
local function split(run, list)
    local gone = S.Gone(run)
    if not gone then return end
    local start = GetServerTime() - gone + (run.lost or 0)
    local char = DUI.DB.Character()
    local function fits(k)
        return type(k) == "table" and type(k.times) == "table" and k.map == run.map and k.level == run.level
            and type(k.start) == "number" and math.abs(k.start - start) <= S.SAME_RUN
    end
    if not fits(S.splits) then
        wipe(S.seen)
        S.splits = fits(char.questKey) and char.questKey or { map = run.map, level = run.level, start = start, times = {} }
        char.questKey = S.splits
    end
    for _, g in ipairs(list) do
        if g.kind ~= "bar" then
            if not g.done then
                S.seen[g.index] = true
            elseif S.seen[g.index] and not S.splits.times[g.index] then
                S.splits.times[g.index] = math.floor(gone)
            end
        end
    end
end

-- The words at a goal's right end in the fuller key timer.
local function detail(sc)
    if sc.run then split(sc.run, sc.goals) end
    for _, g in ipairs(sc.goals) do
        if g.kind == "bar" then
            if g.exact then
                g.pct = g.exact
                g.right = string.format("%.2f%%", g.exact)
            end
        else
            local at = g.done and S.splits and S.splits.times[g.index]
            g.right = at and DUI.FormatClock(at) or ""
        end
    end
end

-- The game's own widgets for this scenario, read as data. Its frames stay out of
-- it: made from an addon they would run the game's code tainted, which breaks on
-- the first hidden number in a fight.
local function widgetReaders()
    local T, W = api(Enum, "UIWidgetVisualizationType") or {}, C_UIWidgetManager
    local out = {}
    local function add(name, fn, read)
        if T[name] ~= nil and type(api(W, fn)) == "function" then out[T[name]] = { fn = W[fn], read = read } end
    end
    local function header(into, w)
        local tier = str(w.tierText)
        if tier then into.tier, into.tierSpell = tier, num(w.tierTooltipSpellID) end
        for i, c in ipairs(list(w.currencies)) do
            local text = str(c.text)
            if text then
                local leading = str(c.leadingText)
                into.currencies[#into.currencies + 1] = { icon = num(c.iconFileID), tip = str(c.tooltip),
                    text = leading and (leading .. " " .. text) or text,
                    lives = tier and i == 1 and not leading and tonumber(text) or nil }
            end
        end
        for _, sp in ipairs(list(w.spells)) do
            if num(sp.spellID) and sp.shownState ~= 0 then into.spells[#into.spells + 1] = { id = sp.spellID, tip = str(sp.tooltip) } end
        end
    end
    local function text(into, w, id)
        local t = str(w.text)
        if t then into.lines[#into.lines + 1] = { key = "w" .. id, text = t, tip = str(w.tooltip), order = num(w.orderIndex) or 0 } end
    end
    local function bar(into, w, id)
        local lo, hi, v = num(w.barMin), num(w.barMax), num(w.barValue)
        if not (lo and hi and v and hi > lo) then return text(into, w, id) end
        into.lines[#into.lines + 1] = { key = "w" .. id, text = str(w.text) or str(w.overrideBarText) or "",
            pct = math.floor((v - lo) / (hi - lo) * 100 + 0.5), tip = str(w.tooltip), order = num(w.orderIndex) or 0 }
    end
    local function clock(into, w, id)
        local lo, v = num(w.timerMin), num(w.timerValue)
        if not (lo and v and v > lo) then return end
        into.lines[#into.lines + 1] = { key = "w" .. id, text = str(w.headerText) or "", left = v - lo,
            tip = str(w.timerTooltip), order = num(w.orderIndex) or 0 }
    end
    add("ScenarioHeaderDelves", "GetScenarioHeaderDelvesWidgetVisualizationInfo", header)
    add("ScenarioHeaderCurrenciesAndBackground", "GetScenarioHeaderCurrenciesAndBackgroundWidgetVisualizationInfo", header)
    add("ScenarioHeaderTimer", "GetScenarioHeaderTimerWidgetVisualizationInfo", clock)
    add("StatusBar", "GetStatusBarWidgetVisualizationInfo", bar)
    add("IconAndText", "GetIconAndTextWidgetVisualizationInfo", text)
    add("TextWithState", "GetTextWithStateWidgetVisualizationInfo", text)
    add("TextWithSubtext", "GetTextWithSubtextWidgetVisualizationInfo", text)
    add("TextureAndText", "GetTextureAndTextVisualizationInfo", text)
    add("IconTextAndBackground", "GetIconTextAndBackgroundWidgetVisualizationInfo", text)
    return out
end

S.sets = {}   -- the widget sets on show: updates for any other are skipped
local readers
local function widgets(into, setID)
    if not num(setID) then return end
    S.sets[setID] = true
    readers = readers or widgetReaders()
    for _, w in ipairs(list(call(api(C_UIWidgetManager, "GetAllWidgetsBySetID"), setID))) do
        local r = num(w.widgetType) and readers[w.widgetType]
        local info = r and call(r.fn, w.widgetID)
        if type(info) == "table" and info.shownState ~= 0 and info.state ~= 0 then r.read(into, info, tostring(w.widgetID)) end
    end
end

-- The powers picked up on the way: a delve's (the game leaves its tales out), or
-- the ones a Torghast run collects.
local function powers()
    local out = {}
    if call(api(C_ScenarioInfo, "IsTieredEntranceScenario")) == true and call(api(C_DelvesUI, "HasActiveTale")) ~= true then
        for _, id in ipairs(list(call(api(C_ScenarioInfo, "GetTieredEntranceActiveSpells")))) do
            if num(id) then out[#out + 1] = { id = id } end
        end
    elseif call(api(C_MawBuffs, "HasAnyMawBuffs")) == true then
        for i = 1, 44 do
            local a = call(api(C_MawBuffs, "GetMawBuff"), i)
            if type(a) == "table" and num(a.spellId) then
                out[#out + 1] = { id = a.spellId, icon = num(a.icon), n = num(a.applications) }
            end
        end
    end
    return out
end

-- Bonus goals. A step that replaces an unfinished one waits for it, as in the game.
local function bonusSteps()
    local C, out = C_Scenario, {}
    if call(api(C, "IsInScenario")) ~= true then return out end
    local steps, hidden = list(call(api(C, "GetBonusSteps"))), {}
    local function info(step) return call(api(C_ScenarioInfo, "GetScenarioStepInfo"), step) end
    local function read(step, step2info)
        return goals(step2info.numCriteria, function(i) return call(api(C_ScenarioInfo, "GetCriteriaInfoByStep"), step, i) end)
    end
    for _, pair in ipairs(list(call(api(C, "GetSupersededObjectives")))) do
        local later, first = pair[1], pair[2]
        local st = num(first) and info(first)
        if type(st) == "table" and num(later) then
            local done = true
            for _, o in ipairs(read(first, st)) do done = done and o.done end
            hidden[done and first or later] = true
        end
    end
    for _, step in ipairs(steps) do
        local st = num(step) and not hidden[step] and info(step)
        if type(st) == "table" and yes(st.shouldShowBonusObjective) then
            out[#out + 1] = { id = step, objs = read(step, st), failed = yes(st.stepFailed) or nil,
                              title = str(st.title), reward = num(call(api(C, "GetBonusStepRewardQuestID"), step)) }
        end
    end
    return out
end

-- Everything on show, or nil outside a scenario.
function S.Read()
    if not S.ON then return nil end
    wipe(S.sets)
    local info = call(api(C_ScenarioInfo, "GetScenarioInfo"))
    info = type(info) == "table" and info or {}
    local stage, stages = num(info.currentStage) or 0, num(info.numStages) or 0
    local into = { currencies = {}, spells = {}, lines = {} }
    local sc = { stage = stage, stages = stages, kind = kindOf(num(info.type)), id = num(info.scenarioID),
                 xp = num(info.xp) or 0, money = num(info.money) or 0, goals = {}, casts = {}, bonus = {}, powers = powers() }
    if stages <= 0 then
        -- An outdoor event the game counts in the tracker.
        widgets(into, call(api(C_UIWidgetManager, "GetObjectiveTrackerWidgetSetID")))
        if #into.lines == 0 and #sc.powers == 0 then return nil end
        sc.kind, sc.name = "zone", str(call(GetRealZoneText)) or L["Objectives"]
        sc.lines = into.lines
        return sc
    end
    sc.name = str(info.name) or L["Objectives"]
    if sc.kind == "dungeon" or sc.kind == "key" then sc.name = str(call(GetInstanceInfo)) or sc.name end
    if sc.kind == "proving" then sc.name = word("TRACKER_HEADER_PROVINGGROUNDS", sc.name) end
    sc.complete = stage > stages or yes(info.isComplete) or nil
    local id, kind = timer()
    if id and kind == "key" and sc.kind == "key" then sc.run = readKey(id) end
    if id and kind == "wave" then sc.run = readWave(id) end
    local st = call(api(C_ScenarioInfo, "GetScenarioStepInfo"))
    st = type(st) == "table" and st or {}
    sc.title, sc.desc = str(st.title), str(st.description)
    local quiet = num(SCENARIO_FLAG_SUPRESS_STAGE_TEXT) and num(info.flags) and bit.band(info.flags, SCENARIO_FLAG_SUPRESS_STAGE_TEXT) ~= 0
    sc.quiet = quiet or nil
    if not sc.complete and not (sc.run and sc.run.wave) then
        if S.showGoals ~= false then
            local pct = num(st.weightedProgress)
            if pct then
                sc.goals[1] = { index = 1, kind = "bar", pct = math.max(0, math.min(100, math.floor(pct + 0.5))), text = sc.desc or "", done = pct >= 100 }
            else
                sc.goals = goals(st.numCriteria, function(i) return call(api(C_ScenarioInfo, "GetCriteriaInfo"), i) end)
            end
        end
        if sc.kind == "key" and S.More() then
            sc.more = true
            detail(sc)
        end
        for _, sp in ipairs(list(st.spells)) do
            if num(sp.spellID) then
                sc.casts[#sc.casts + 1] = { id = "spell" .. sp.spellID, spell = sp.spellID, name = str(sp.name) or "", icon = num(sp.icon) }
            end
        end
    end
    widgets(into, st.widgetSetID)
    for _, set in ipairs(S.WIDGET_SETS) do widgets(into, set) end
    table.sort(into.lines, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.key < b.key
    end)
    sc.currencies, sc.spells, sc.lines, sc.tier, sc.tierSpell = into.currencies, into.spells, into.lines, into.tier, into.tierSpell
    sc.bonus = bonusSteps()
    if sc.id and call(api(C_LFGList, "CanCreateScenarioGroup"), sc.id) == true then sc.group = sc.id end
    return sc
end

-- ---------------------------------------------------------------------
-- Blocks for the list
-- ---------------------------------------------------------------------

-- What stands at the right end of the section's header, and its color.
function S.Right(sc)
    if sc.run and sc.run.level and sc.run.level > 0 then return "+" .. sc.run.level, "pop" end
    if sc.tier then
        return tonumber(sc.tier) and L["Tier %s"]:format(sc.tier) or sc.tier, "pop"
    end
    if sc.kind == "dungeon" or sc.kind == "key" then
        local done, all = 0, 0
        for _, g in ipairs(sc.goals) do
            if g.kind ~= "bar" then all = all + 1; if g.done then done = done + 1 end end
        end
        if all > 0 then return done .. "/" .. all, done > 0 and "GOOD" or "VALUE" end
    elseif sc.stages > 1 and not sc.complete then
        return sc.stage .. "/" .. sc.stages, "VALUE"
    end
    return "", "VALUE"
end

-- A dungeon's bosses as { done, all }, for the pieces of the header's line.
local function bosses(sc)
    local parts
    for _, g in ipairs(sc.goals) do
        if g.kind ~= "bar" then
            parts = parts or { done = 0, all = 0 }
            parts.all = parts.all + 1
            if g.done then parts.done = parts.done + 1 end
        end
    end
    return parts
end

function S.StageTitle(sc)
    if sc.quiet or sc.stages <= 1 or sc.kind == "zone" then return sc.title end
    local stage = sc.stage == sc.stages and word("SCENARIO_STAGE_FINAL", L["Final Stage"])
        or word("SCENARIO_STAGE", L["Stage %d"]):format(sc.stage)
    return sc.title and (stage .. ": " .. sc.title) or stage
end

local function height(text, size, width, measure)
    local h = measure and measure(text, size, width)
    return math.max(size + Layout.LEADING, type(h) == "number" and math.ceil(h) or 0)
end

-- Goal lines, from y down. plain: a boss list (tick or nub on the left, count always
-- shown); otherwise the lines a quest's objectives have.
local function goalLines(lines, objs, o, measure, y, plain, pre)   -- pre: keeps two lists' keys apart
    local size = o.sizes.objective
    pre = pre or ""
    for _, g in ipairs(objs) do
        if not (o.hideDone and g.done) then
            local x = plain and S.GOAL_X or Layout.OBJ_X
            local room = o.width - x - (g.kind ~= "text" and (g.kind == "bar" and g.right and S.FINE_W or Layout.COUNT_W) or 0)
            local key = pre .. g.index
            y = y + (plain and #lines > 0 and S.GOAL_STEP or 0) + (plain and 0 or Layout.LINE_GAP)
            local h = height(g.text, size, room, measure)
            lines[#lines + 1] = { key = (plain and "goal:" or "obj:") .. key, kind = plain and "goal" or "obj", y = y, h = h, obj = g }
            y = y + h
            if g.kind == "bar" and (not g.done or g.right) then
                y = y + Layout.BAR_TOP
                lines[#lines + 1] = { key = "bar:" .. key, kind = "bar", y = y, h = Layout.BAR_H, pct = g.pct, x = x, full = g.done or nil }
                y = y + Layout.BAR_H + Layout.BAR_BOTTOM
            end
            if g.left then
                y = y + Layout.LINE_GAP
                lines[#lines + 1] = { key = "clock:" .. key, kind = "clock", y = y, h = size + Layout.LEADING, x = x, clock = "g" .. key }
                S.ends["g" .. key] = GetTime() + g.left
                y = y + size + Layout.LEADING
            end
        end
    end
    return y
end

local function titled(lines, text, o, measure)
    if o.caps then text = Style.Upper(text) end
    local h = height(text, o.sizes.title, o.width - Layout.TITLE_X, measure)
    lines[1] = { key = "title", kind = "title", y = 0, h = h, text = text }
    return h
end

-- Copies of the goals without their seconds, so a block is the same from one
-- second to the next (Layout.Same).
local function still(objs)
    for _, g in ipairs(objs) do if g.left then g.left = true end end
end

-- header, push: Layout.Build's own.
function S.Layout(sc, o, measure, header, push, gap)
    wipe(S.ends)
    S.forces = nil
    S.PullSoon()
    if not sc then S.run = nil; return end
    S.run = sc.run
    local right, ink = S.Right(sc)
    -- A boss list in a dungeon; elsewhere the stage reads like a quest.
    local plain = sc.kind == "dungeon" or sc.kind == "key"
    header("scenario", sc.name, right, nil, ink, plain and bosses(sc) or nil)
    if (o.folds or {}).scenario then return end
    local function block(b)
        b.scen, b.soft = sc, true
        push(b)
    end
    if sc.run then block({ key = "scen:run", kind = "run", run = sc.run, more = sc.more, h = sc.run.wave and S.WAVE_H or S.RUN_H }) end
    local lives = sc.currencies and sc.currencies[1]
    if lives or #(sc.spells or {}) > 0 or #sc.powers > 0 then block({ key = "scen:strip", kind = "strip", h = S.STRIP_H }) end
    local lines, y = {}, 0
    if plain then
        for _, g in ipairs(sc.goals) do
            if not g.done and g.kind ~= "bar" then g.next = true; break end
        end
        for _, g in ipairs(sc.goals) do
            if sc.more and g.kind == "bar" and not g.done and g.total then S.forces = { line = "bar:" .. g.index, total = g.total } end
        end
    end
    if sc.complete then
        y = titled(lines, sc.kind == "dungeon" and word("DUNGEON_COMPLETED", L["Dungeon complete"])
            or word("SCENARIO_COMPLETED_GENERIC", L["Complete"]), o, measure)
        -- What finishing it paid, for as long as the section stays.
        local paid = {}
        if S.reward and S.reward.xp > 0 then paid[1] = { index = "xp", kind = "text", text = "+" .. DUI.Thousands(S.reward.xp) .. " XP" } end
        if S.reward and S.reward.money > 0 then paid[#paid + 1] = { index = "money", kind = "text", text = DUI.MoneyString(S.reward.money) } end
        y = goalLines(lines, paid, o, measure, y, false)
    else
        local title = not plain and S.StageTitle(sc)
        if title then y = titled(lines, title, o, measure) end
        y = goalLines(lines, sc.goals, o, measure, y, plain)
    end
    if #lines > 0 then
        block({ key = "scen:goals", kind = "scen", lines = lines, h = y + (plain and 2 or gap), gap = plain and 2 or gap,
                state = not plain and (sc.complete and "ready" or "active") or nil, stage = true })
    end
    still(sc.goals)
    for _, c in ipairs(sc.casts) do
        local cl = {}
        local h = titled(cl, c.name, o, measure)
        block({ key = "scen:" .. c.id, kind = "scen", lines = cl, h = math.max(h, 24) + gap, gap = gap, cast = c, item = true })
    end
    for _, w in ipairs(sc.lines or {}) do
        local wl = {}
        local g = { index = w.key, text = w.text, kind = w.pct and "bar" or "text", pct = w.pct, left = w.left }
        local wh = goalLines(wl, { g }, { sizes = o.sizes, width = o.width }, measure, 0, true)
        still({ g })
        block({ key = "scen:" .. w.key, kind = "scen", lines = wl, h = wh + 4, gap = 4, tip = w.tip, stage = w.tip == nil })
    end
    for i, st in ipairs(sc.bonus) do
        local bl, by = {}, 0
        if plain then
            -- One small label over all of a dungeon's bonus bosses.
            if i == 1 then
                bl[1] = { key = "group", kind = "group", y = 4, h = Style.SIZE.tiny + Layout.LEADING, text = L["Bonus"] }
                by = 4 + bl[1].h
            end
            for _, g in ipairs(st.objs) do g.bonus, g.failed = true, g.failed or st.failed end
            by = goalLines(bl, st.objs, o, measure, by, true, "b" .. st.id .. ":")
            still(st.objs)
            local last = i == #sc.bonus and gap or S.GOAL_STEP
            block({ key = "scen:bonus:" .. st.id, kind = "scen", lines = bl, h = by + last, gap = last, bonus = st })
        else
        by = titled(bl, st.title or word("TRACKER_HEADER_BONUS_OBJECTIVES", L["Bonus objective"]), o, measure)
        by = goalLines(bl, st.objs, o, measure, by, false, "b" .. st.id .. ":")
        still(st.objs)
        block({ key = "scen:bonus:" .. st.id, kind = "scen", lines = bl, h = by + gap, gap = gap, bonus = st,
                state = st.failed and "failed" or "active" })
        end
    end
end

-- ---------------------------------------------------------------------
-- Painting
-- ---------------------------------------------------------------------

local function ink(fs, c) DUI.Palette.Paint(fs, "SetTextColor", c, 1) end

local function pieceTip(b, build)
    if not GameTooltip then return end
    GameTooltip:SetOwner(b, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPRIGHT", b, "TOPLEFT", -6, 0)
    DUI.Tips.Clear()
    build(DUI.Tips)
    DUI.Tips.Flush(GameTooltip)
    GameTooltip:Show()
end
local function tipOff() if GameTooltip then GameTooltip:Hide() end end

-- A small icon with its own hover: an affix, a power, a delve's lives.
local function newPiece(f)
    local p = CreateFrame("Frame", nil, f)
    p:SetSize(S.AFFIX, S.AFFIX)
    p.icon = p:CreateTexture(nil, "ARTWORK")
    p.icon:SetAllPoints()
    p:EnableMouse(true)
    p:SetScript("OnEnter", function(self) DUI.SafeCall(self.enter, self) end)
    p:SetScript("OnLeave", tipOff)
    return p
end
local function framed(p)
    if not p.shell then
        Style.CropIcon(p.icon)
        Style.Shell(p, { lean = true, borderPx = 1, noBackground = true, noBevel = true })
        p.shell = true
    end
end
-- Two pools per block: `pieces` have a frame around them, `lives` are bare icons.
local function piece(f, pool, i)
    f[pool] = f[pool] or {}
    f[pool][i] = f[pool][i] or newPiece(f)
    f[pool][i]:Show()
    return f[pool][i]
end
local function hideFrom(f, pool, i)
    for k = i, #(f[pool] or {}) do f[pool][k]:Hide() end
end

local function affixTip(self)
    local name, desc = call(api(C_ChallengeMode, "GetAffixInfo"), self.affix)
    if not str(name) then return end
    pieceTip(self, function(T) T.Title(name); if str(desc) then T.Text(desc) end end)
end

local function spellTip(self)
    if not GameTooltip then return end
    if self.tip then return pieceTip(self, function(T) T.Text(self.tip) end) end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetSpellByID(self.spell)
    GameTooltip:Show()
end

local function newRun(f)
    f.time = Style.Text(f, S.CLOCK, "LEFT", ns.MEDIA.font)
    f.time:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.limit = Style.Text(f, Style.SIZE.small, "LEFT", ns.MEDIA.font)
    f.limit:SetPoint("BOTTOMLEFT", f.time, "BOTTOMRIGHT", 6, 2)
    f.deaths = CreateFrame("Frame", nil, f)
    f.deaths:EnableMouse(true)
    f.deaths:SetHeight(14)
    f.deaths:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -20)
    f.deaths.text = Style.Text(f.deaths, Style.SIZE.small, "RIGHT", ns.MEDIA.font)
    f.deaths.text:SetPoint("RIGHT")
    f.deaths.skull = f.deaths:CreateTexture(nil, "ARTWORK")
    f.deaths.skull:SetTexture(BLACK_SKULL)
    f.deaths.skull:SetSize(12, 12)
    f.deaths.skull:SetPoint("RIGHT", f.deaths.text, "LEFT", -3, 0)
    f.deaths:SetScript("OnLeave", tipOff)
    f.deaths:SetScript("OnEnter", function(self)
        DUI.SafeCall(pieceTip, self, function(T)
            local run = f.block.run
            T.Title(word("CHALLENGE_MODE_DEATH_COUNT_TITLE", L["%d deaths"]):format(run.deaths))
            T.Text(word("CHALLENGE_MODE_DEATH_COUNT_DESCRIPTION", L["Time lost: %s"]):format(DUI.FormatClock(run.lost)))
        end)
    end)
    f.bar = Style.Bar(f, nil, ns.MEDIA.bars.progress)
    f.bar:SetHeight(Layout.BAR_H)
    f.marks = {}
    for i, m in ipairs(S.MARKS) do
        local t = f.bar:CreateTexture(nil, "OVERLAY")
        t:SetTexture(Look.WHITE)
        local label = Style.Text(f, Style.SIZE.tiny, "CENTER", ns.MEDIA.font)
        label:SetText(m[2])
        label.english = true
        f.marks[i] = { line = t, label = label, share = m[1], name = m[2] }
    end
end

-- The clock, its bar and which upgrades are still in reach. Once a second.
local function paintClock(f)
    local run = f.block and f.block.run
    local more = run and f.block.more
    local left = run and S.TimeLeft(run, more)
    if not left then return end
    local over = left < 0
    f.time:SetText(over and "+" .. DUI.FormatClock(-left) or DUI.FormatClock(left))
    ink(f.time, left <= 0 and Style.INK.BAD or Style.INK.VALUE)
    f.limit:SetText(over and L["over time"] or "/ " .. DUI.FormatClock(run.limit))
    f.bar:SetValue(math.max(0, left))   -- a second is a tenth of a pixel: nothing to ease
    for _, m in ipairs(f.marks) do
        local spare = left - S.MarkAt(run, m.share)
        m.label:SetText(more and spare >= 0 and m.name .. "  " .. DUI.FormatClock(spare) or m.name)
        ink(m.label, spare >= 0 and Style.INK.GOOD or Style.INK.OFF)
    end
end

local function paintRun(f, b, look)
    local run, w = b.run, look.width
    ink(f.limit, run.depleted and Style.INK.WARN or Style.INK.LABEL)
    local affixes = run.affixes or {}
    for i, id in ipairs(affixes) do
        local p = piece(f, "pieces", i)
        framed(p)
        local _, _, icon = call(api(C_ChallengeMode, "GetAffixInfo"), id)
        p.icon:SetTexture(num(icon))
        p.affix, p.enter = id, affixTip
        p:ClearAllPoints()
        p:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(#affixes - i) * S.AFFIX_STEP, -1)
    end
    hideFrom(f, "pieces", #affixes + 1)
    local dead = run.deaths and run.deaths > 0
    f.deaths:SetShown(dead == true or run.wave ~= nil)
    if run.wave then
        f.deaths.text:SetText(run.endless and (run.wave .. (run.score and " · " .. run.score or "")) or (run.wave .. "/" .. run.waves))
        ink(f.deaths.text, Style.INK.VALUE)
        f.deaths:EnableMouse(false)
    elseif dead then
        f.deaths.text:SetText(run.deaths .. (run.lost > 0 and "  -" .. DUI.FormatClock(run.lost) or ""))
        ink(f.deaths.text, Style.INK.BAD)
        f.deaths:EnableMouse(true)
    end
    f.deaths.skull:SetShown(dead == true)
    f.deaths:SetWidth(math.max(20, (Look.Number(f.deaths.text:GetStringWidth()) or 30) + 16))
    f.bar:ClearAllPoints()
    f.bar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -S.BAR_Y)
    f.bar:SetWidth(w - 2)
    f.bar:SetMinMaxValues(0, run.limit)
    Look.PaintBar(f.bar, look)
    -- With their times the two labels are wide: on a narrow list they move apart.
    local apart = 0
    if b.more then
        f.marks[1].label:SetText(f.marks[1].name .. "  00:00")
        local wide = (Look.Number(f.marks[1].label:GetStringWidth()) or 42) + 6
        local gap = (w - 2) * (S.MarkAt(run, f.marks[2].share) - S.MarkAt(run, f.marks[1].share)) / run.limit
        apart = math.max(0, wide - gap) / 2
    end
    for i, m in ipairs(f.marks) do
        local x = (w - 2) * S.MarkAt(run, m.share) / run.limit
        m.line:SetShown(not run.wave)
        m.label:SetShown(not run.wave)
        m.line:ClearAllPoints()
        m.line:SetSize(DUI.Pixel.Px(f, 1.5), Layout.BAR_H)
        m.line:SetPoint("CENTER", f.bar, "LEFT", x, 0)
        DUI.Palette.Paint(m.line, "SetVertexColor", Style.INK.VALUE, 0.9)
        m.label:ClearAllPoints()
        m.label:SetPoint("TOP", f.bar, "BOTTOMLEFT", x + (i == 1 and -apart or apart), -3)
    end
    paintClock(f)
end

local function powersTip(self)
    pieceTip(self, function(T)
        T.Title(L["Powers"])
        for _, p in ipairs(self.rest) do
            local name = str(call(api(C_Spell, "GetSpellName"), p.id))
            if name then T.Text(p.n and p.n > 1 and (name .. " x" .. p.n) or name) end
        end
    end)
end

local function textTip(self)
    if self.tip then pieceTip(self, function(T) T.Text(self.tip) end) end
end

-- Lives on the left, one icon each; powers on the right, newest kept in sight.
local function paintStrip(f, b, look)
    local sc, n, x = b.scen, 0, 0
    for _, c in ipairs(sc.currencies or {}) do
        local many = c.lives and c.lives >= 1 and c.lives <= S.LIVES_MAX and c.lives or nil
        for k = 1, many or 1 do
            n = n + 1
            local p = piece(f, "lives", n)
            p:SetSize(S.LIFE, S.LIFE)
            p.icon:SetTexture(c.icon)
            p.tip, p.enter = c.tip, textTip
            p:ClearAllPoints()
            p:SetPoint("TOPLEFT", f, "TOPLEFT", x + (k - 1) * S.LIFE_STEP, -3)
        end
        x = x + (many or 1) * S.LIFE_STEP
        f.words = f.words or {}
        local fs = f.words[n] or Style.Text(f, Style.SIZE.small, "LEFT", ns.MEDIA.font)
        f.words[n] = fs
        fs:SetText(many and "" or c.text)
        ink(fs, Style.INK.VALUE)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", f, "TOPLEFT", x + 3, -2)
        fs:SetShown(not many)
        if not many then x = x + (Look.Number(fs:GetStringWidth()) or 10) + 9 end
    end
    for k, fs in pairs(f.words or {}) do if k > n then fs:Hide() end end
    local all = {}
    for _, s in ipairs(sc.spells or {}) do all[#all + 1] = s end
    for _, s in ipairs(sc.powers) do all[#all + 1] = s end
    local room = math.max(1, math.floor((look.width - x - 24) / S.AFFIX_STEP))
    local shown = #all > room and room or #all
    for i = 1, shown do
        local s, p = all[i], piece(f, "pieces", i)
        framed(p)
        p.icon:SetTexture(s.icon or call(api(C_Spell, "GetSpellTexture"), s.id))
        p.spell, p.tip, p.enter = s.id, s.tip, spellTip
        p:ClearAllPoints()
        p:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(shown - i) * S.AFFIX_STEP - (#all > shown and 24 or 0), 0)
    end
    hideFrom(f, "lives", n + 1)
    hideFrom(f, "pieces", shown + 1)
    if not f.more then
        f.more = CreateFrame("Frame", nil, f)
        f.more:SetSize(22, S.AFFIX)
        f.more:SetPoint("TOPRIGHT")
        f.more:EnableMouse(true)
        f.more.text = Style.Text(f.more, Style.SIZE.small, "RIGHT", ns.MEDIA.font)
        f.more.text:SetPoint("RIGHT")
        f.more:SetScript("OnEnter", function(self) DUI.SafeCall(powersTip, self) end)
        f.more:SetScript("OnLeave", tipOff)
    end
    f.more:SetShown(#all > shown)
    f.more.rest = {}
    for i = shown + 1, #all do f.more.rest[#f.more.rest + 1] = all[i] end
    f.more.text:SetText("+" .. (#all - shown))
    Style.InkText(f.more.text, "pop")
end

Rows.KINDS.run = { new = newRun, paint = paintRun }
Rows.KINDS.strip = { new = function() end, paint = paintStrip }

-- A boss or a forces line: a tick once done, a small diamond until then.
Rows.LINES.goal = {
    new = function(f, l)
        l.count = Style.Text(f, 11, "RIGHT", ns.MEDIA.font)
        l.tick = f:CreateTexture(nil, "ARTWORK")
        l.tick:SetTexture(Look.ICONS.tick)
        l.tick:SetDesaturated(true)
        l.tick:SetSize(Rows.TICK, Rows.TICK)
        l.nub = f:CreateTexture(nil, "ARTWORK")
        l.nub:SetTexture(Look.WHITE)
        l.nub:SetSize(S.NUB, S.NUB)
        l.nub:SetRotation(math.pi / 4)
        l.core = f:CreateTexture(nil, "ARTWORK", nil, 1)
        l.core:SetTexture(Look.WHITE)
        l.core:SetSize(S.CORE, S.CORE)
        l.core:SetRotation(math.pi / 4)
        l.core:SetPoint("CENTER", l.nub, "CENTER")
        l.sheen = Rows.NewSheen(f)
    end,
    paint = function(f, l, ln, b, look, fx)
        local o, size = ln.obj, look.s.objective
        local counted = o.kind ~= "text"
        Style.SetTextSize(l.label, size)
        Style.SetTextSize(l.count, size)
        l.label:SetText(o.text)
        l.label:ClearAllPoints()
        l.label:SetPoint("TOPLEFT", f, "TOPLEFT", S.GOAL_X, -ln.y)
        l.label:SetWidth(look.width - S.GOAL_X - (counted and (o.kind == "bar" and o.right and S.FINE_W or Layout.COUNT_W) or 0))
        ink(l.label, o.done and Style.INK.GOOD or o.failed and Style.INK.BAD or Style.INK.TEXT)
        l.count:ClearAllPoints()
        l.count:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -ln.y)
        DUI.Motion.Roll(l.count, o.right or o.kind == "count" and (o.have .. "/" .. o.need) or (o.kind == "bar" and (o.pct .. "%")) or "",
            nil, tostring(f.key) .. tostring(l.key))
        if o.kind == "bar" and not o.done then Style.InkText(l.count, "pop")
        else ink(l.count, o.done and not (o.right and o.kind ~= "bar") and Style.INK.GOOD or Style.INK.VALUE) end
        l.count:SetShown(counted)
        l.tick:ClearAllPoints()
        l.tick:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -(ln.y + 2))
        l.tick:SetVertexColor(Look.Color(look, "tick"))
        l.tick:SetShown(o.done)
        l.nub:ClearAllPoints()
        l.nub:SetPoint("CENTER", f, "TOPLEFT", 6, -(ln.y + math.floor((size + Layout.LEADING) / 2)))
        if o.next then
            local r, g, bl = Style.AccentAt(S.NEXT)
            l.nub:SetVertexColor(r, g, bl, 1)
            if fx and l.last and not l.last.next then DUI.Motion.Pop(l.nub, 0.4, DUI.Motion.SLOW) end
        else
            DUI.Palette.Paint(l.nub, "SetVertexColor", Style.INK.OFF, 1)
        end
        l.nub:SetShown(not o.done)
        DUI.Palette.Paint(l.core, "SetVertexColor", Style.BACKGROUND, 1)
        l.core:SetShown(o.bonus == true and not o.done)
        if fx and l.last and o.done and not l.last.done then
            Rows.Sheen(l, f, 1, 1, 1)
            DUI.Motion.Pop(l.tick, 0.6, DUI.Motion.NORMAL)
        end
        l.last = { done = o.done, next = o.next }
    end,
}

Rows.LINES.group = {
    paint = function(f, l, ln, _, look)
        Style.SetTextSize(l.label, Style.SIZE.tiny)
        l.label:SetText(Style.Upper(ln.text))
        l.label:ClearAllPoints()
        l.label:SetPoint("TOPLEFT", f, "TOPLEFT", S.GOAL_X, -ln.y)
        l.label:SetWidth(look.width - S.GOAL_X)
        ink(l.label, Style.INK.LABEL)
    end,
}

local function paintLeft(l, look, left)
    l.label:SetText(Rows.TimerText(left))
    l.label:SetTextColor(Look.Color(look, left < 60 and "timerUrgent" or "timer"))
end
Rows.LINES.clock = {
    paint = function(f, l, ln, _, look)
        Style.SetTextSize(l.label, look.s.objective)
        l.label:ClearAllPoints()
        l.label:SetPoint("TOPLEFT", f, "TOPLEFT", ln.x, -ln.y)
        l.label:SetWidth(look.width - ln.x)
        paintLeft(l, look, math.max(0, (S.ends[ln.clock] or 0) - GetTime()))
    end,
}

-- What the enemies you're fighting are worth, as a pale part after the forces bar's
-- fill. Those numbers are secret in a key, so they are never added up: each enemy has
-- a bar of its own on the dungeon's whole scale, standing on the end of the one before.
local pullEvents
local pullHears = false   -- its events are registered
local function seg(p, i)
    local s = p.segs[i]
    if not s then
        s = CreateFrame("StatusBar", nil, p)
        s:SetStatusBarTexture(Look.WHITE)
        p.segs[i] = s
    end
    return s
end

local function pullOff()
    if pullHears then
        pullEvents:UnregisterAllEvents()
        pullHears = false
    end
    local p = S.pull
    if not p then return end
    p:Hide()
    for _, s in ipairs(p.segs) do s:Hide() end
end

function S.PaintPull()
    local f = S.forces and ns.Tracker.frames["scen:goals"]
    local l = f and f.lines[S.forces.line]
    if not l then return pullOff() end
    local p = S.pull
    if not p then
        p = CreateFrame("Frame", nil, UIParent)
        p:SetClipsChildren(true)
        p.segs = {}
        S.pull = p
        pullEvents = CreateFrame("Frame")
        pullEvents:SetScript("OnEvent", S.PullSoon)
    end
    if not pullHears then
        pullHears = true
        for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
            pullEvents:RegisterEvent(e)
        end
    end
    if p.bar ~= l.bar then
        p.bar = l.bar
        p:SetParent(l.bar)
        p:ClearAllPoints()
        p:SetAllPoints(l.bar)
    end
    p:SetFrameLevel(l.bar:GetFrameLevel() + 1)
    p:Show()
    local r, g, b = Style.Accent()
    local k = S.PULL_LIGHT
    r, g, b = r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k
    local n, after = 0, l.bar:GetStatusBarTexture()
    for i = 1, 40 do
        local unit = "nameplate" .. i
        if yes(UnitExists(unit)) and yes(UnitCanAttack("player", unit)) and yes(UnitAffectingCombat(unit)) and not yes(UnitIsDead(unit)) then
            local worth = call(api(C_ScenarioInfo, "GetUnitCriteriaProgressValues"), unit)
            if type(worth) ~= "nil" then
                n = n + 1
                local s = seg(p, n)
                s:SetStatusBarColor(r, g, b, S.PULL_ALPHA)
                s:SetSize(l.bar:GetWidth(), Layout.BAR_H)
                s:SetMinMaxValues(0, S.forces.total)
                s:ClearAllPoints()
                s:SetPoint("TOPLEFT", after, "TOPRIGHT", 0, 0)
                s:SetValue(worth)
                DUI.Motion.AlphaTo(s, 1, DUI.Motion.FAST)
                after = s:GetStatusBarTexture()
            end
        end
    end
    for i = n + 1, #p.segs do DUI.Motion.AlphaTo(p.segs[i], 0, 0, true) end
end

-- After the list has settled, once for a burst: a pack coming into view is many events.
local soon
function S.PullSoon()
    if soon or not (S.forces or S.pull) and not S.More() then return end
    soon = true
    C_Timer.After(0.05, function()
        soon = nil
        DUI.SafeCall(S.PaintPull)
    end)
end

-- Once a second, from the tracker's own timer tick. Nothing on the clock: nothing to do.
function S.Tick()
    if not S.ON or not (S.run or next(S.ends)) then return end
    local frames = ns.Tracker.frames
    if S.run and frames["scen:run"] then paintClock(frames["scen:run"]) end
    if S.forces then S.PaintPull() end
    if not next(S.ends) then return end
    local look = ns.Tracker.Look()
    for _, f in pairs(frames) do
        if f.kind == "scen" and f.block then
            for _, ln in ipairs(f.block.lines) do
                local l = ln.kind == "clock" and f.lines[ln.key]
                local ends = l and S.ends[ln.clock]
                if ends then paintLeft(l, look, math.max(0, ends - GetTime())) end
            end
        end
    end
end

-- ---------------------------------------------------------------------
-- The mouse
-- ---------------------------------------------------------------------

local function beside(f)
    GameTooltip:SetOwner(f, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPRIGHT", f, "TOPLEFT", -ns.Clicks.TIP_GAP, 0)
end

-- The run's own hover: a key that ran out of time, or went in depleted.
local function runTip(f, run)
    if run.wave then return end
    local title, text
    if (S.TimeLeft(run) or 1) <= 0 then
        title = word("CHALLENGE_MODE_TIMES_UP", L["Time's up"])
        text = not run.depleted and word("CHALLENGE_MODE_TIMES_UP_LOOT")
            or word(UnitIsGroupLeader("player") == true and "CHALLENGE_MODE_TIMES_UP_NO_LOOT_LEADER" or "CHALLENGE_MODE_TIMES_UP_NO_LOOT")
    elseif run.depleted then
        title = word("CHALLENGE_MODE_DEPLETED_KEYSTONE", L["Depleted keystone"])
        text = word("CHALLENGE_MODE_KEYSTONE_DEPLETED_AT_START")
    end
    if not title then return end
    beside(f)
    DUI.Tips.Clear()
    DUI.Tips.Title(title)
    if text then DUI.Tips.Text(text) end
    DUI.Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

local function stageTip(f, sc)
    local T = DUI.Tips
    if not (sc.title or sc.desc) then return end
    beside(f)
    T.Clear()
    if sc.quiet or sc.stages <= 1 then T.Title(sc.title or sc.name)
    else
        T.Title(word("SCENARIO_STAGE_STATUS", L["Stage %d of %d"]):format(math.min(sc.stage, sc.stages), sc.stages))
        if sc.title then T.Sub(sc.title) end
    end
    if sc.desc then T.Gap(); T.Text(sc.desc) end
    if sc.quiet and (sc.xp > 0 or sc.money > 0) then
        T.Gap(); T.Sub(L["Rewards"])
        if sc.xp > 0 then T.Text(sc.xp .. " XP", T.VALUE) end
        if sc.money > 0 then T.Text(DUI.MoneyString(sc.money), T.MONEY) end
    end
    if sc.group then T.Gap(); T.Hint(L["Right-click: more"]) end
    T.Flush(GameTooltip)
    GameTooltip:Show()
    -- Other addons add their own lines to the game's stage tooltip on this.
    if EventRegistry and EventRegistry.TriggerEvent then
        DUI.SafeCall(EventRegistry.TriggerEvent, EventRegistry, "Scenario.ObjectTracker_OnEnter", GameTooltip)
    end
end

function S.OnEnter(f)
    local b = f.block
    if b.cast then Rows.Hover(f, true) end
    if not (GameTooltip and DUI:Get("Quests", "rowTips")) then return end
    if b.run then return runTip(f, b.run) end
    if b.cast then
        beside(f)
        GameTooltip:SetSpellByID(b.cast.spell)
        return GameTooltip:Show()
    end
    if b.bonus then
        local reward = b.bonus.reward
        if reward and reward ~= 0 then
            local lines = ns.Details.Rewards(reward)
            if #lines == 0 then return end
            beside(f)
            DUI.Tips.Clear()
            DUI.Tips.Title(b.bonus.title or L["Bonus objective"])
            DUI.Tips.Sub(L["Rewards"])
            for _, line in ipairs(lines) do DUI.Tips.Text(line, DUI.Tips.VALUE) end
            DUI.Tips.Flush(GameTooltip)
            GameTooltip:Show()
        end
        return
    end
    if b.tip then
        beside(f)
        DUI.Tips.Clear()
        DUI.Tips.Text(b.tip)
        DUI.Tips.Flush(GameTooltip)
        return GameTooltip:Show()
    end
    if b.stage then stageTip(f, b.scen) end
end

-- Right-click: find a group for a scenario the group finder lists.
function S.OnClick(f, button)
    local sc = f.block.scen
    if button ~= "RightButton" or not (sc and sc.group) then return end
    DUI.Widgets.OpenMenu(f, { "group" }, { group = L["Find a group@@action"] }, nil, function()
        if InCombatLockdown() then return DUI.ShowError(ns.Clicks.IN_COMBAT) end
        if type(LFGListUtil_FindScenarioGroup) == "function" then DUI.Lfg.Retail.FindFor("scenario", sc.group) end
    end)
end

-- ---------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------

S.EVENTS = { "SCENARIO_UPDATE", "SCENARIO_CRITERIA_UPDATE", "SCENARIO_SPELL_UPDATE", "SCENARIO_COMPLETED",
    "SCENARIO_CRITERIA_SHOW_STATE_UPDATE", "SCENARIO_BONUS_VISIBILITY_UPDATE", "ACTIVE_DELVE_DATA_UPDATE",
    "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_RESET", "CHALLENGE_MODE_DEATH_COUNT_UPDATED",
    "WORLD_STATE_TIMER_START", "WORLD_STATE_TIMER_STOP", "PROVING_GROUNDS_SCORE_UPDATE",
    "UPDATE_UI_WIDGET", "UPDATE_ALL_UI_WIDGETS" }

-- The sound of a scenario starting, and of each stage after it. The game's
-- tracker played them.
local function stageSound()
    local info = call(api(C_ScenarioInfo, "GetScenarioInfo"))
    if type(info) ~= "table" or kindOf(num(info.type)) == "key" then return end
    local stage, stages = num(info.currentStage) or 0, num(info.numStages) or 0
    local id
    if stage == 1 then
        local d = call(api(C_ScenarioInfo, "GetDisplayInfo"))
        id = type(d) == "table" and num(d.startSoundKitID)
    elseif stage > 1 and stage <= stages then
        id = api(SOUNDKIT, "UI_SCENARIO_STAGE_END")
    end
    if id then PlaySound(id) end
end

function S.OnEvent(event, a, b, c)
    if event == "UPDATE_UI_WIDGET" then
        if type(a) ~= "table" or not S.sets[num(a.widgetSetID) or 0] then return end
    elseif event == "SCENARIO_CRITERIA_SHOW_STATE_UPDATE" then
        S.showGoals = yes(a)
    elseif event == "PROVING_GROUNDS_SCORE_UPDATE" then
        S.score = num(a)
    elseif event == "SCENARIO_UPDATE" then
        if yes(a) then
            S.reward = nil
            stageSound()
        end
    elseif event == "SCENARIO_COMPLETED" then
        S.reward = { xp = num(b) or 0, money = num(c) or 0 }
    elseif event == "CHALLENGE_MODE_START" then
        -- A key opens a folded section, as the game's tracker does.
        S.began = nil
        ns.Tracker.Folds().scenario = nil
    end
    ns.Tracker.Queue(true, true, event ~= "CHALLENGE_MODE_START" and event ~= "WORLD_STATE_TIMER_START")
end

-- Torghast's powers have no event of their own, only your buffs changing.
local auras
function S.WatchPowers(sc)
    local on = sc ~= nil and (call(IsInJailersTower) == true or call(api(C_MawBuffs, "HasAnyMawBuffs")) == true)
    if on == (S.watching == true) then return end
    S.watching = on
    auras = auras or CreateFrame("Frame")
    if on then
        auras:SetScript("OnEvent", function() ns.Tracker.Queue(true, true, true) end)
        auras:RegisterUnitEvent("UNIT_AURA", "player")
    else
        auras:UnregisterEvent("UNIT_AURA")
    end
end

function S.Enable()
    if not S.ON then return end
    S.showGoals = call(api(C_Scenario, "ShouldShowCriteria")) ~= false
    for _, e in ipairs(S.EVENTS) do DUI.RegisterEvent(e, S.OnEvent) end
end
