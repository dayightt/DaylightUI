-- Small automations on the Quality of Life page: the combat log that starts and stops
-- with the instance, talking heads hidden or silent, and the keystone that goes into the
-- font of power by itself. All off until switched on.
local stub = require("stub")

local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end

-- Puts globals in place for one world; the next stub.Load takes them away again.
local function install(globals)
    local was = {}
    for name in pairs(globals) do was[name] = rawget(_G, name) end
    for name, v in pairs(globals) do _G[name] = v end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        for name in pairs(globals) do _G[name] = was[name] end
    end
end

local function set(key, v)
    DaylightUI:Set("QoL", key, v)
    stub.RunTimers()
end

local function hiddenRow(key)
    local O = DaylightUI.Options
    local page = O.GetPage("QoL.qol")
    for _, g in ipairs(page.groups) do
        for _, item in ipairs(g.items) do
            if item.key == key then return O.IsHidden(page, item) end
        end
    end
    error("no row " .. key)
end

local function chatCount(text)
    local n = 0
    for _, m in ipairs(stub.chat) do if m:find(text, 1, true) then n = n + 1 end end
    return n
end

-- ---------------------------------------------------------------------
-- Combat log
-- ---------------------------------------------------------------------

local ON, OFF = "Combat being logged to Logs\\WoWCombatLog.txt", "Combat logging disabled."
local log   -- on, calls, refuse, cvar, written

local function logWorld(opts)
    opts = opts or {}
    log = { on = opts.on == true, calls = {}, refuse = opts.refuse or 0, cvar = opts.advanced or "1", written = 0 }
    stub.Load({ game = opts.game, qol = true, before = function()
        install({
            LoggingCombat = function(on)
                if on == nil then return log.on end
                log.calls[#log.calls + 1] = on
                if log.refuse > 0 then log.refuse = log.refuse - 1; return nil end
                log.on = on and true or false
                return log.on
            end,
            C_ChatInfo = setmetatable({ IsLoggingCombat = function() return log.on, log.cvar == "1" end },
                { __index = _G.C_ChatInfo }),
            COMBATLOGENABLED = ON, COMBATLOGDISABLED = OFF,
            ADVANCED_COMBAT_LOGGING = "Advanced Combat Logging", NETWORK_LABEL = "Network",
        })
        if opts.saved then _G.DaylightUIDB = opts.saved end
        if opts.inside then stub.SetInstance(opts.inside[1]); stub.instanceID = opts.inside[2] end
    end })
    stub.units.player = stub.units.player or { name = "Tester", class = "WARRIOR", isPlayer = true, friend = true }
    if opts.advanced then
        install({
            GetCVar = function(name) if name == "advancedCombatLogging" then return log.cvar end return nil end,
            SetCVar = function(name) if name == "advancedCombatLogging" then log.written = log.written + 1 end end,
        })
    end
    T.truthy(stub.qol.CombatLog, "CombatLog.lua is in tests/stub.lua's list of files")
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    stub.RunTimers()
end

-- A loading screen into a kind of instance (nil: back out to the open world).
local function go(kind, id, difficulty)
    stub.SetInstance(kind)
    stub.instanceID, stub.difficulty = id, difficulty
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    stub.FireEvent("ZONE_CHANGED_NEW_AREA")
    stub.RunTimers()
end

T.test("combat log: off until switched on, on both games", function()
    for _, game in ipairs({ "forever", "retail" }) do
        logWorld({ game = game })
        T.eq(DaylightUI:Get("QoL", "combatLog"), false)
        go("raid", 409, 9)
        go(nil)
        T.eq(#log.calls, 0, game .. ": the log is never touched")
        clean()
    end
end)

T.test("combat log: starts in a raid, stops on leaving, one chat line each", function()
    for _, game in ipairs({ "forever", "retail" }) do
        logWorld({ game = game })
        set("combatLog", true)
        T.eq(#log.calls, 0, "nothing in the open world")
        go("raid", 409, 9)
        T.eq(log.on, true, game .. ": started")
        go("raid", 409, 9)   -- a loading screen inside the raid
        T.eq(#log.calls, 1, game .. ": started once")
        T.eq(chatCount(ON), 1)
        go(nil)
        T.eq(log.on, false, game .. ": stopped")
        go(nil)
        T.eq(#log.calls, 2)
        T.eq(chatCount(OFF), 1)
        clean()
    end
end)

T.test("combat log: a log the player started before the raid is never stopped", function()
    logWorld({ on = true })
    set("combatLog", true)
    go("raid", 409, 9)
    go(nil)
    T.eq(#log.calls, 0)
    T.eq(log.on, true)
    set("combatLog", false)
    T.eq(log.on, true, "nor when the option goes off")
    clean()
end)

T.test("combat log: a reload inside the raid still knows which log is its own", function()
    logWorld()
    set("combatLog", true)
    go("raid", 409, 9)
    logWorld({ on = true, saved = _G.DaylightUIDB, inside = { "raid", 409 } })
    T.eq(#log.calls, 0, "still running, left alone")
    go(nil)
    T.eq(log.on, false, "its own log stops on leaving")
    -- The player's log over the same reload stays theirs.
    logWorld({ on = true, saved = _G.DaylightUIDB, inside = { "raid", 409 } })
    go(nil)
    T.eq(log.on, true)
    clean()
end)

T.test("combat log: a relog that ended the log says nothing outside", function()
    logWorld()
    set("combatLog", true)
    go("raid", 409, 9)
    logWorld({ saved = _G.DaylightUIDB })
    T.eq(#log.calls, 0)
    T.eq(chatCount(OFF), 0)
    -- A log the player starts now is theirs.
    LoggingCombat(true)
    go("raid", 409, 9)
    go(nil)
    T.eq(log.on, true)
    clean()
end)

T.test("combat log: turned off by hand inside, it stays off until the next instance", function()
    logWorld()
    set("combatLog", true)
    go("raid", 409, 9)
    LoggingCombat(false)
    stub.units.player.ghost = true
    go(nil)   -- the run back
    stub.units.player.ghost = nil
    go("raid", 409, 9)
    T.eq(log.on, false, "a death and a loading screen don't bring it back")
    go(nil)
    go("raid", 469, 9)
    T.eq(log.on, true, "the next raid logs again")
    clean()
end)

T.test("combat log: a ghost running back keeps the log; coming alive outside ends it", function()
    logWorld()
    set("combatLog", true)
    go("raid", 409, 9)
    stub.units.player.ghost = true
    go(nil)
    T.eq(log.on, true, "still running on the way back")
    T.eq(chatCount(OFF), 0)
    stub.units.player.ghost = nil
    stub.FireEvent("PLAYER_UNGHOST")
    stub.RunTimers()
    T.eq(log.on, false, "the spirit healer: you left")
    clean()
end)

T.test("combat log: only the places picked, changed while standing in one", function()
    logWorld({ game = "retail" })
    set("combatLog", true)
    go("pvp", 529, 0)
    T.eq(log.on, false, "battlegrounds aren't picked at first")
    set("combatLogBattlegrounds", true)
    T.eq(log.on, true)
    set("combatLogBattlegrounds", false)
    T.eq(log.on, false)
    go("arena", 1505, 0)
    T.eq(log.on, false)
    set("combatLogArenas", true)
    T.eq(log.on, true)
    go("scenario", 2664, 208)
    T.eq(log.on, false, "a delve is none of them")
    clean()
end)

T.test("combat log: a key starts it inside the dungeon, with no loading screen", function()
    logWorld({ game = "retail" })
    set("combatLogDungeons", false)
    set("combatLog", true)
    go("party", 2660, 23)
    T.eq(log.on, false, "no key yet")
    -- The event comes first, the difficulty a moment later.
    stub.FireEvent("CHALLENGE_MODE_START", 503)
    stub.difficulty = 8
    stub.RunTimers()
    T.eq(log.on, true)
    go(nil)
    T.eq(log.on, false)
    clean()
end)

T.test("combat log: says once when advanced logging is off, and never changes it", function()
    logWorld({ advanced = "0" })
    set("combatLog", true)
    for _ = 1, 2 do go("raid", 409, 9); go(nil) end
    T.eq(chatCount("Advanced Combat Logging is off"), 1)
    T.eq(log.written, 0)
    logWorld({ advanced = "1" })
    set("combatLog", true)
    go("raid", 409, 9)
    T.eq(chatCount("Advanced Combat Logging"), 0)
    clean()
end)

T.test("combat log: when the game doesn't start it, it asks again a few times, then stops", function()
    logWorld({ refuse = 1 })
    set("combatLog", true)
    go("raid", 409, 9)
    T.eq(log.on, true, "the second try")
    T.eq(chatCount(ON), 1)
    logWorld({ refuse = 99 })
    set("combatLog", true)
    go("raid", 409, 9)
    T.eq(#log.calls, stub.qol.CombatLog.TRIES)
    T.eq(chatCount(ON), 0, "never says it started")
    clean()
end)

T.test("combat log: keys and arenas are left off the page on Forever", function()
    for _, game in ipairs({ "forever", "retail" }) do
        logWorld({ game = game })
        for _, key in ipairs({ "combatLog", "combatLogDungeons", "combatLogRaids", "combatLogBattlegrounds" }) do
            T.eq(hiddenRow(key), false, game .. ": " .. key)
        end
        for _, key in ipairs({ "combatLogKeys", "combatLogArenas", "hideTalkingHead", "muteTalkingHead", "autoKeystone" }) do
            T.eq(hiddenRow(key), game == "forever", game .. ": " .. key)
        end
    end
end)

-- ---------------------------------------------------------------------
-- Talking heads
-- ---------------------------------------------------------------------

local head   -- sounds started and stopped, the line up now

-- The game's frame, as TalkingHeadUI.lua runs it (shown while a line plays, its voice's
-- handle in voHandle, closed a second after TALKINGHEAD_CLOSE).
local function gameHead()
    local f = CreateFrame("Frame", "TalkingHeadFrame", UIParent)
    f:Hide()
    for _, e in ipairs({ "TALKINGHEAD_REQUESTED", "TALKINGHEAD_CLOSE", "SOUNDKIT_FINISHED", "LOADING_SCREEN_ENABLED" }) do
        f:RegisterEvent(e)
    end
    f:SetScript("OnEvent", function(self, event, handle)
        if event == "TALKINGHEAD_REQUESTED" then
            if self.voHandle then StopSound(self.voHandle); self.voHandle = nil end
            local display, _, vo = C_TalkingHead.GetCurrentLineInfo()
            if display and display ~= 0 then
                self:Show()
                local ok, h = PlaySound(vo, "Talking Head", true, true)
                if ok then self.voHandle = h end
            end
        elseif event == "TALKINGHEAD_CLOSE" then
            if self.voHandle then StopSound(self.voHandle, 2000) end
            self.voHandle = nil
            self:Hide()
        elseif event == "SOUNDKIT_FINISHED" then
            if self.voHandle == handle then self.voHandle = nil end
        else
            if self.voHandle then StopSound(self.voHandle); self.voHandle = nil end
            self:Hide()
        end
    end)
    return f
end

local function headWorld(opts)
    opts = opts or {}
    head = { playing = {}, started = 0, line = { 100, 1, 5001 } }
    stub.Load({ game = opts.game or "retail", qol = true, before = function()
        install({
            C_TalkingHead = { GetCurrentLineInfo = function() return head.line[1], head.line[2], head.line[3] end },
            PlaySound = function(kit, channel)
                if channel ~= "Talking Head" then return end
                head.started = head.started + 1
                head.playing[head.started] = kit
                return true, head.started
            end,
            StopSound = function(h) head.playing[h] = nil end,
        })
        if not opts.late then gameHead() end
    end })
    T.truthy(stub.qol.TalkingHead, "TalkingHead.lua is in tests/stub.lua's list of files")
    if opts.late then gameHead() end
end

local function line(kit)
    head.line = { 100, 1, kit }
    stub.FireEvent("TALKINGHEAD_REQUESTED")
    stub.RunTimers()
end
local function voices()
    local n = 0
    for _ in pairs(head.playing) do n = n + 1 end
    return n
end

T.test("talking head: untouched until switched off", function()
    headWorld()
    line(5001)
    T.eq(TalkingHeadFrame:IsShown(), true)
    T.eq(voices(), 1)
    T.eq(head.started, 1, "one voice, the game's")
    clean()
end)

T.test("talking head: hidden, it never shows, its voice plays once and ends with the line", function()
    headWorld()
    set("hideTalkingHead", true)
    line(5001)
    T.eq(TalkingHeadFrame:IsShown(), false)
    T.eq(voices(), 1, "the voice still plays")
    line(5002)
    T.eq(voices(), 1, "the next line replaces it")
    T.eq(head.playing[2], 5002)
    stub.FireEvent("TALKINGHEAD_CLOSE")
    T.eq(voices(), 0)
    line(5003)
    stub.FireEvent("LOADING_SCREEN_ENABLED")
    T.eq(voices(), 0, "a loading screen ends it")
    clean()
end)

T.test("talking head: switched back on, the next line shows and closes as before", function()
    headWorld()
    set("hideTalkingHead", true)
    line(5001)
    set("hideTalkingHead", false)
    line(5002)
    T.eq(TalkingHeadFrame:IsShown(), true)
    T.eq(voices(), 1, "the voice from while it was hidden gives way")
    stub.FireEvent("TALKINGHEAD_CLOSE")
    T.eq(TalkingHeadFrame:IsShown(), false)
    T.eq(voices(), 0)
    clean()
end)

T.test("talking head: hidden while one is up, that one still closes by itself", function()
    headWorld()
    line(5001)
    set("hideTalkingHead", true)
    T.eq(TalkingHeadFrame:IsShown(), true, "not torn down in the middle")
    line(5002)
    T.eq(voices(), 1, "never two voices")
    stub.FireEvent("TALKINGHEAD_CLOSE")
    T.eq(TalkingHeadFrame:IsShown(), false, "nothing stuck")
    T.eq(voices(), 0)
    line(5003)
    T.eq(TalkingHeadFrame:IsShown(), false)
    clean()
end)

T.test("talking head: silenced, whichever hears the line first, the game's frame or Daylight UI", function()
    for _, late in ipairs({ false, true }) do
        headWorld({ late = late })
        line(5001)
        set("muteTalkingHead", true)
        T.eq(voices(), 0, "the line speaking now stops")
        line(5002)
        T.eq(TalkingHeadFrame:IsShown(), true, "the box still shows")
        T.eq(voices(), 0)
        set("hideTalkingHead", true)
        stub.FireEvent("TALKINGHEAD_CLOSE")
        line(5003)
        T.eq(TalkingHeadFrame:IsShown(), false)
        T.eq(voices(), 0, "hidden and silent")
        set("muteTalkingHead", false)
        line(5004)
        T.eq(voices(), 1)
        clean()
    end
end)

T.test("talking head: a line the game keeps secret plays nothing and errors nowhere", function()
    headWorld()
    set("hideTalkingHead", true)
    head.line = { stub.Secret(100), 1, stub.Secret(5001) }
    stub.FireEvent("TALKINGHEAD_REQUESTED")
    stub.RunTimers()
    T.eq(voices(), 0)
    clean()
end)

T.test("talking head: a saved setting does nothing on Forever", function()
    headWorld({ game = "forever" })
    set("hideTalkingHead", true)
    line(5001)
    T.eq(TalkingHeadFrame:IsShown(), true, "the game's frame is left alone")
    clean()
end)

-- ---------------------------------------------------------------------
-- Keystone
-- ---------------------------------------------------------------------

local KEY, HERE, ELSEWHERE = 180653, 2660, 2662
local DUNGEON = { [503] = HERE, [505] = ELSEWHERE }   -- a key's dungeon -> its instance
local font   -- slotted, started, bags, held

local function keyLink(dungeon) return "|cffa335ee|Hkeystone:" .. KEY .. ":" .. dungeon .. ":12:9:10:147|h[Keystone]|h|r" end

local function fontWorld(opts)
    opts = opts or {}
    font = { started = 0, slots = 0, bags = opts.bags or { [2] = { id = KEY, link = keyLink(503) } }, refuse = opts.refuse }
    stub.Load({ game = opts.game or "retail", qol = true, before = function()
        local item = { IsItemKeystoneByID = function(id) return id == KEY end }
        install({
            C_ChallengeMode = {
                HasSlottedKeystone = function() return font.slotted ~= nil end,
                GetMapUIInfo = function(d) if DUNGEON[d] then return "Dungeon", d, 1800, 1, 1, DUNGEON[d] end end,
                SlotKeystone = function()
                    font.slots = font.slots + 1
                    if font.refuse or not stub.cursor then return end
                    font.slotted, stub.cursor = stub.cursor.from, nil
                end,
                StartChallengeMode = function() font.started = font.started + 1 end,
            },
            C_MythicPlus = {
                GetOwnedKeystoneChallengeMapID = function() return opts.owned end,
                GetOwnedKeystoneMapID = function() return DUNGEON[opts.owned] end,
            },
            C_Item = setmetatable(item, { __index = _G.C_Item }),
            C_Container = setmetatable({
                GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
                GetContainerItemID = function(bag, slot) local s = bag == 0 and font.bags[slot]; return s and s.id or nil end,
                GetContainerItemLink = function(bag, slot) local s = bag == 0 and font.bags[slot]; return s and s.link or nil end,
                GetContainerItemInfo = function() end,
                PickupContainerItem = function(_, slot)
                    if stub.cursor then error("the item in your hand was swapped into the bag") end
                    stub.cursor = { "item", font.bags[slot].id, from = slot }
                end,
            }, { __index = _G.C_Container }),
            CursorHasItem = function() return stub.cursor ~= nil and stub.cursor[1] == "item" end,
        })
        stub.cursor = nil
    end })
    T.truthy(stub.qol.Keystone, "Keystone.lua is in tests/stub.lua's list of files")
    -- The game's window hears the event after Daylight UI does, and empties the font as it shows.
    local f = CreateFrame("Frame", "ChallengesKeystoneFrame", UIParent)
    f:Hide()
    f:RegisterEvent("CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN")
    f:SetScript("OnEvent", function(self) font.slotted = nil; self:Show() end)
    stub.SetInstance("party")
    stub.instanceID, stub.difficulty = HERE, 23
end
local function open()
    stub.FireEvent("CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN")
    stub.RunTimers()
end

T.test("keystone: stays in the bag until switched on", function()
    fontWorld()
    open()
    T.eq(font.slots, 0)
    T.isnil(stub.cursor)
    clean()
end)

T.test("keystone: goes in as the window opens, and never starts the run", function()
    fontWorld()
    set("autoKeystone", true)
    open()
    T.eq(font.slotted, 2)
    T.isnil(stub.cursor, "nothing left in your hand")
    T.eq(font.started, 0)
    clean()
end)

T.test("keystone: only the key for this dungeon", function()
    fontWorld({ bags = { [1] = { id = 6948, link = "|Hitem:6948|h" }, [3] = { id = KEY, link = keyLink(505) } } })
    set("autoKeystone", true)
    open()
    T.eq(font.slots, 0, "a key for another dungeon stays in the bag")
    fontWorld({ bags = { [3] = { id = KEY, link = keyLink(505) }, [5] = { id = KEY, link = keyLink(503) } } })
    set("autoKeystone", true)
    open()
    T.eq(font.slotted, 5, "the right one of two")
    -- A link that doesn't name the dungeon: the game's word on the key you own.
    fontWorld({ bags = { [4] = { id = KEY, link = "|Hitem:" .. KEY .. "|h" } }, owned = 503 })
    set("autoKeystone", true)
    open()
    T.eq(font.slotted, 4)
    clean()
end)

T.test("keystone: not in a fight; after it, only while the window is still open", function()
    for _, closed in ipairs({ false, true }) do
        fontWorld()
        set("autoKeystone", true)
        stub.EnterCombat()
        open()
        T.eq(font.slots, 0, "nothing in the fight")
        if closed then ChallengesKeystoneFrame:Hide() end
        stub.LeaveCombat()
        stub.RunTimers()
        T.eq(font.slots, closed and 0 or 1)
        clean()
    end
end)

T.test("keystone: an item in your hand and a key already in are left alone", function()
    fontWorld()
    set("autoKeystone", true)
    stub.cursor = { "item", 6948 }
    open()
    T.eq(font.slots, 0)
    T.eq(stub.cursor[2], 6948, "still in your hand")
    stub.cursor = nil
    -- Put in by hand, or by another addon, before Daylight UI gets to it.
    stub.FireEvent("CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN")
    font.slotted = 9
    stub.RunTimers()
    T.eq(font.slots, 0)
    clean()
end)

T.test("keystone: one the font refuses goes back in the bag", function()
    fontWorld({ refuse = true })
    set("autoKeystone", true)
    open()
    T.eq(font.slots, 1)
    T.isnil(stub.cursor, "not left in your hand")
    clean()
end)

T.test("keystone: a saved setting does nothing on Forever", function()
    fontWorld({ game = "forever" })
    set("autoKeystone", true)
    open()
    T.eq(font.slots, 0)
    clean()
end)
