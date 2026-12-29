-- A small fake of the client API that DaylightUI's non-UI files touch, so
-- they run under plain LuaJIT. Tests arrange client state through this table.

local stub = {}

-- ---------------------------------------------------------------------
-- Secret values: a wrapper that errors on any use, including comparisons
-- (== nil / ~= nil) and truthiness tests, which the client also treats as
-- errors. Plain Lua can't trap == nil / ~= nil against nil through a
-- metatable (they never invoke __eq), so this stub can't reproduce that
-- particular error; tests/test_secrets.lua scans the source for those
-- comparisons instead of exercising them at runtime.
-- ---------------------------------------------------------------------

local SecretMT = {}
local function secretError() error("attempt to use a secret value", 2) end
for _, m in ipairs({ "__index", "__newindex", "__concat", "__len", "__lt", "__le", "__add",
                     "__sub", "__mul", "__div", "__mod", "__pow", "__unm", "__call" }) do
    SecretMT[m] = secretError
end
SecretMT.__tostring = function() return "<secret>" end
-- Joining with .. is allowed in the client (since 12.0.0): it gives a secret string.
SecretMT.__concat = function(a, b)
    local function plain(v) return (type(v) == "table" and rawget(v, "__secret")) and rawget(v, "__value") or v end
    return stub.Secret(tostring(plain(a)) .. tostring(plain(b)))
end

local function isSecret(v) return type(v) == "table" and rawget(v, "__secret") == true end
_G.issecretvalue = isSecret
_G.debugprofilestop = function() return os.clock() * 1000 end

function stub.Secret(v) return setmetatable({ __secret = true, __value = v }, SecretMT) end
-- For asserts only: the value inside a secret (a plain value comes back as is).
-- Addon code can't do this in game, but a test checking what was drawn can.
function stub.Plain(v) if isSecret(v) then return rawget(v, "__value") end return v end
-- For asserts only: the text a FontString shows, secret or not.
function stub.Text(fs) return fs.__plainText end

-- ---------------------------------------------------------------------
-- Output and errors
-- ---------------------------------------------------------------------

stub.chat, stub.errors = {}, {}
_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) stub.chat[#stub.chat + 1] = msg end }
_G.geterrorhandler = function() return function(err) stub.errors[#stub.errors + 1] = tostring(err) end end

function stub.ChatContains(text)
    for _, m in ipairs(stub.chat) do
        if string.find(m, text, 1, true) then return true end
    end
    return false
end

-- ---------------------------------------------------------------------
-- Widgets
-- ---------------------------------------------------------------------

local frames, named = {}, {}
local frameIndex = setmetatable({}, { __mode = "k" })
stub.frames = frames
-- Lookups kept up to date as widgets are made, re-parented and registered, so
-- nothing has to scan every widget. kids[parent] = { [child] = true } and
-- byEvent[event] = { list (made order, sorted when dirty), set }.
local kids, byEvent = {}, {}
local function adopt(w, p)
    local old = rawget(w, "__parent")
    if old ~= nil and kids[old] then kids[old][w] = nil end
    if p ~= nil then
        local s = kids[p]
        if not s then s = {}; kids[p] = s end
        s[w] = true
    end
end
local function listen(w, e)
    local b = byEvent[e]
    if not b then b = { list = {}, set = {} }; byEvent[e] = b end
    if not b.set[w] then b.set[w] = true; b.list[#b.list + 1] = w; b.dirty = true end
end
-- Every widget that was ever given an OnUpdate, in the order the widgets were
-- made. Only a few of the tens of thousands have one.
local updaters, isUpdater = {}, {}
local function noteUpdater(w, script)
    local at = frameIndex[w]
    if script ~= "OnUpdate" or isUpdater[w] or not at then return end
    isUpdater[w] = true
    local i = #updaters
    while i > 0 and frameIndex[updaters[i]] > at do i = i - 1 end
    table.insert(updaters, i + 1, w)
end
-- The first one made after w (the first of all without w), so a walk also meets
-- the frames made on the way.
function stub.NextUpdater(w)
    local at = w and frameIndex[w] or 0
    local lo, hi = 1, #updaters + 1
    while lo < hi do
        local mid = math.floor((lo + hi) / 2)
        if frameIndex[updaters[mid]] > at then hi = mid else lo = mid + 1 end
    end
    return updaters[lo]
end
local Widget = {}
-- For local tools that add to the fake game (the mouse, the keyboard).
stub.Widget = Widget
-- One shared no-op for every unmodelled method. A new closure per call cost
-- a fifth of the heavy tests' run time.
local NOOP = function() end
-- Unmodelled methods are a no-op when the real client has a method of that name
-- (tests/widget_api.lua, from the game's API docs) and nil otherwise, as in game.
-- Before that list loads (stub.realMethods nil), every capitalized name is a no-op.
stub.unknownMethods = {}
-- Locked objects, which the client refuses to addon code with "bad self".
-- A forbidden object (__forbidden) is always locked. While auras are secret
-- (stub.AurasRestricted: combat, or a restriction such as a PvP match, even
-- between fights), an aura button the client made and everything made on it
-- (__inAura) lock once its initializeFrame has run (__auraLock), and so does a
-- texture handed to AddDispelTypeTexture (__handed). The game's CreateFrame in
-- Blizzard_AuraContainerFrameProviders.lua adds DenyTaintedAccessWhenAurasAreSecret
-- right after init. Only addon code is refused; tests and the game's code may look.
-- This runs on every method call, so the cheap per-object checks come first.
local function isLocked(t)
    if rawget(t, "__forbidden") then return true end
    local ab = rawget(t, "__inAura")
    if not rawget(t, "__handed") then
        if ab == nil or rawget(ab, "__auraLock") ~= true then return false end
    -- Handed over inside an aura button's initializeFrame: the game applies
    -- its access restrictions after init returns (AuraContainerCustomFrameProviderMixin:CreateFrame).
    elseif ab ~= nil and rawget(ab, "__auraLock") ~= true then
        return false
    end
    return stub.AurasRestricted()
end
-- Does a key start with a capital (a client method name)? Asked on every method
-- call, so the answer is cached per key. A pattern call here kept LuaJIT from
-- compiling the sweeps and doubled their time.
local CAPITAL = setmetatable({}, { __index = function(t, k)
    local b = type(k) == "string" and string.byte(k, 1)
    local v = b and b >= 65 and b <= 90 or false
    t[k] = v
    return v
end })
local function fromAddon(level)
    local info = debug.getinfo(level + 1, "S")
    local src = info and info.source or ""
    return string.sub(src, 1, 1) == "@" and not string.find(src, "^@%.?/?tests[/\\]")
end
stub.lockErrors, stub.lockSites = 0, {}
local function badSelf(k)
    return function()
        stub.lockErrors = stub.lockErrors + 1
        local level, info = 2, debug.getinfo(2, "Sl")
        while info and info.what == "C" do   -- through pcall to the caller
            level = level + 1
            info = debug.getinfo(level, "Sl")
        end
        local site = (info and (info.short_src .. ":" .. info.currentline) or "?") .. " " .. k
        stub.lockSites[site] = (stub.lockSites[site] or 0) + 1
        error("calling '" .. k .. "' on bad self (Attempt to access forbidden object from code tainted by an AddOn)", 2)
    end
end
-- A secret argument passed from addon code to a method the docs say refuses one
-- (stub.refusesSecrets, from tests/widget_api.lua) errors as in game. The caller
-- is only inspected when a secret is actually passed.
stub.secretArgErrors = 0
local guarded = {}
local function guardSecrets(k, m)
    local byM = guarded[k]
    if not byM then byM = setmetatable({}, { __mode = "k" }); guarded[k] = byM end
    local g = byM[m]
    if not g then
        g = function(self, ...)
            for i = 1, select("#", ...) do
                if isSecret((select(i, ...))) and fromAddon(1) then
                    stub.secretArgErrors = stub.secretArgErrors + 1
                    error(string.format("bad argument #%d to '%s' (Secret values are only allowed during untainted execution for this argument.)", i, k), 2)
                end
            end
            return m(self, ...)
        end
        byM[m] = g
    end
    return g
end
local function method(k, m)
    local refuses = stub.refusesSecrets
    if refuses and refuses[k] then return guardSecrets(k, m) end
    return m
end
-- Methods only a Button (or CheckButton) has. On a plain Frame the game has no
-- such method, so calling one is "attempt to call method (a nil value)".
local BUTTON_ONLY = {}
for _, k in ipairs({ "GetHighlightTexture", "GetNormalTexture", "GetPushedTexture", "GetCheckedTexture",
                     "SetHighlightTexture", "SetNormalTexture", "SetPushedTexture", "SetCheckedTexture",
                     "LockHighlight", "UnlockHighlight" }) do BUTTON_ONLY[k] = true end
local WidgetMT = {
    __index = function(t, k)
        local cap = CAPITAL[k]
        -- isLocked's own first checks, repeated here to save the call: nearly every
        -- widget has none of the three.
        if cap and (rawget(t, "__inAura") or rawget(t, "__forbidden") or rawget(t, "__handed"))
            and k ~= "IsForbidden" and isLocked(t) and fromAddon(2) then
            return badSelf(k)
        end
        local m = Widget[k]
        if m ~= nil then
            local refuses = stub.refusesSecrets
            if refuses and refuses[k] then return guardSecrets(k, m) end
            return m
        end
        if cap then
            if BUTTON_ONLY[k] and rawget(t, "__type") == "Frame" then return nil end
            local real = stub.realMethods
            if real == nil or real[k] then return method(k, NOOP) end
            stub.unknownMethods[k] = true
        end
    end,
}

local function new(objType, name, parent, template)
    local w = setmetatable({
        __type = objType, __name = name, __parent = parent, __template = template,
        __shown = true, __events = {}, __unitEvents = {}, __scripts = {}, __attrs = {},
        __points = {}, __scale = 1, __level = parent and ((parent.__level or 0) + 1) or 0,
    }, WidgetMT)
    if type(parent) == "table" then w.__inAura = rawget(parent, "__inAura") end
    adopt(w, parent)
    frames[#frames + 1] = w
    frameIndex[w] = #frames
    if name then _G[name] = w; named[#named + 1] = name end
    return w
end
stub.NewWidget = new

-- Taint, as /dui taint reports it. stub.Mark(t, key, addon) marks a field (a
-- global when t is nil) as written by that addon. Anything else reads as the
-- game's own.
stub.marks = setmetatable({}, { __mode = "k" })
function stub.Mark(t, key, addon)
    t = t or _G
    stub.marks[t] = stub.marks[t] or {}
    stub.marks[t][key] = addon
end
_G.issecurevariable = function(t, k)
    if k == nil then t, k = _G, t end
    local by = stub.marks[t] and stub.marks[t][k]
    if by then return false, by end
    return true, nil
end

-- The nearest ancestor that clips its children, else nil.
function stub.ClipAncestor(frame)
    local p = frame:GetParent()
    while p do
        if p:DoesClipChildren() then return p end
        p = p:GetParent()
    end
end

-- The game's numbered chat channels and their colors, put in place by a test
-- that needs them (stub.Reset undoes it). The rules, from the game's code:
-- - Colors are saved by number (CHANNEL5), rounded to 1/255.
-- - ChangeChatColor saves one and fires UPDATE_CHAT_COLOR at once (a synchronous
--   event in ChatInfoDocumentation.lua); the game's chat code copies it into
--   ChatTypeInfo.
-- - SwapChatChannelsByChannelIndex moves the channels and their saved colors but
--   not ChatTypeInfo, and sends no color event. Inferred from the game's
--   Channels settings swapping ChatTypeInfo themselves
--   (ChatConfigChannelSettings_SwapChannelsByIndex), not seen in game.
-- - The saved colors load with the game's synced settings (SETTINGS_LOADED),
--   which can come after PLAYER_ENTERING_WORLD.
-- - A ChatTypeInfo entry written from addon code is tainted (issecurevariable).
--   Only CHANNELn entries are watched, so pairs(ChatTypeInfo) doesn't list them.
-- names: channel names by number; zones: { [base name] = zoneChannelID };
-- saved: the colors the last session saved (a new session after a relog),
-- which load with h.LoadSettings().
-- Returns { slots, saved, info, sets, zones, LoadSettings, Rejoin, Restore }.
function stub.ChatChannels(names, zones, saved)
    local was = { _G.GetChannelList, _G.C_ChatInfo, _G.ChangeChatColor, _G.ChatTypeInfo }
    local h = { slots = {}, saved = {}, sets = 0, zones = zones }
    for i, n in ipairs(names) do h.slots[i] = n end
    local entries = {}
    local info = {}
    for k, v in pairs(type(was[4]) == "table" and was[4] or {}) do
        if not (type(k) == "string" and k:find("^CHANNEL%d")) then rawset(info, k, v) end
    end
    setmetatable(info, {
        __index = entries,
        __newindex = function(t, k, v)
            if type(k) == "string" and k:find("^CHANNEL%d") then
                entries[k] = v
                stub.Mark(t, k, "DaylightUI")
            else
                rawset(t, k, v)
            end
        end,
    })
    h.info = info
    local function q(v) return math.floor(v * 255 + 0.5) / 255 end
    local function load(t, c) entries[t] = { r = c[1], g = c[2], b = c[3] } end
    for n = 1, 20 do
        h.saved["CHANNEL" .. n] = { 1, 0.75, 0.75 }
        load("CHANNEL" .. n, h.saved["CHANNEL" .. n])
    end
    if saved then
        h.pending = {}
        for t, c in pairs(saved) do h.saved[t], h.pending[t] = c, c end
    end
    _G.ChatTypeInfo = info
    _G.ChangeChatColor = function(t, r, g, b)
        h.sets = h.sets + 1
        local c = { q(r), q(g), q(b) }
        h.saved[t] = c
        load(t, c)
        stub.FireEvent("UPDATE_CHAT_COLOR", t, c[1], c[2], c[3])
    end
    _G.GetChannelList = function()
        local out = {}
        for id = 1, #h.slots do
            if h.slots[id] then out[#out + 1] = id; out[#out + 1] = h.slots[id]; out[#out + 1] = false end
        end
        return unpack(out)
    end
    _G.C_ChatInfo = setmetatable({
        GetChannelInfoFromIdentifier = function(name)
            local base = string.match(name, "^(.-) %- ") or name
            return { name = name, zoneChannelID = (zones or {})[base] or 0 }
        end,
        SwapChatChannelsByChannelIndex = function(a, b)
            h.slots[a], h.slots[b] = h.slots[b], h.slots[a]
            local ta, tb = "CHANNEL" .. a, "CHANNEL" .. b
            h.saved[ta], h.saved[tb] = h.saved[tb], h.saved[ta]
        end,
    }, { __index = was[2] })
    -- The game's synced settings arrive: the saved colors load, then
    -- SETTINGS_LOADED. This can come after PLAYER_ENTERING_WORLD.
    -- They're the colors as the last session left them, even if one was set
    -- since this session began.
    function h.LoadSettings()
        local from = h.pending or h.saved
        h.pending = nil
        for t, c in pairs(from) do
            h.saved[t] = c
            load(t, c)
            stub.FireEvent("UPDATE_CHAT_COLOR", t, c[1], c[2], c[3])
        end
        stub.FireEvent("SETTINGS_LOADED")
    end
    -- Channels rejoin in this order, each on a number that keeps its saved
    -- color: the game sends that color (UPDATE_CHAT_COLOR) as each joins, then
    -- CHANNEL_UI_UPDATE. Assumed from a reload that swapped two channels' colors.
    function h.Rejoin(order)
        h.slots = {}
        for i, n in ipairs(order) do
            h.slots[i] = n
            local t, c = "CHANNEL" .. i, h.saved["CHANNEL" .. i]
            if c then
                load(t, c)
                stub.FireEvent("UPDATE_CHAT_COLOR", t, c[1], c[2], c[3])
            end
        end
        stub.FireEvent("CHANNEL_UI_UPDATE")
    end
    function h.Restore()
        _G.GetChannelList, _G.C_ChatInfo, _G.ChangeChatColor, _G.ChatTypeInfo = was[1], was[2], was[3], was[4]
        if stub.marks[info] then stub.marks[info] = nil end
    end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = h.Restore
    return h
end

-- The game puts a left panel here (UIPanelLayoutFrame.lua: LEFT_OFFSET 16, TOP_OFFSET -116).
function stub.PlacePanel(frame)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
end

-- The game's panel layout (UIParentPanelManager.lua), put in place by a test
-- that needs it. Each panel keeps its layout in "UIPanelLayout-*" attributes,
-- copied from UIPanelWindows the first time anything reads or writes one, and an
-- attribute keeps its writer's taint. ShowUIPanel here runs as the game's own
-- code (a key press, TOGGLESOCIAL), reads the width of the new panel and of
-- every open one (CanShowRightUIPanel, UpdateUIPanelPositions), then hides the
-- open panel in the same area (SetUIPanel), whose OnHide runs inside it. Once
-- it reads an attribute an addon wrote, the rest of the run is tainted, so a
-- protected call in that OnHide is blocked in a fight (seen in game: the
-- spellbook's OnHide, MultiBarBottomLeftButton1:SetShown()).
function stub.PanelManager(windows)
    _G.UIPanelWindows = windows or _G.UIPanelWindows or {}
    local open, clean = {}, nil
    local function setFrameAttributes(frame, attributes)
        frame:SetAttributeNoHandler("UIPanelLayout-defined", true)
        for name, value in pairs(attributes) do frame:SetAttributeNoHandler("UIPanelLayout-" .. name, value) end
    end
    local function get(frame, name)
        if not frame:GetAttribute("UIPanelLayout-defined") then
            local attributes = UIPanelWindows[frame:GetName()]
            if not attributes then return end
            setFrameAttributes(frame, attributes)
        end
        local key = "UIPanelLayout-" .. name
        local by = stub.marks[frame.__attrs] and stub.marks[frame.__attrs][key]
        if by and clean then clean = false; stub.inSecure = stub.inSecure - 1 end
        return frame:GetAttribute(key)
    end
    _G.SetUIPanelAttribute = function(frame, name, value)
        local attributes = UIPanelWindows[frame:GetName()]
        if not attributes then return end
        if not frame:GetAttribute("UIPanelLayout-defined") then setFrameAttributes(frame, attributes) end
        frame:SetAttributeNoHandler("UIPanelLayout-" .. name, value)
    end
    _G.GetUIPanelWidth = function(frame)
        local extra = get(frame, "extraWidth")
        if not extra then
            local fn = get(frame, "extraWidthFunc")
            if fn then extra = fn(frame) end
        end
        return ((get(frame, "width") or frame:GetWidth()) + (extra or 0)) * frame:GetScale()
    end
    _G.ShowUIPanel = function(frame)
        stub.inSecure, clean = (stub.inSecure or 0) + 1, true
        local ok, err = pcall(function()
            local area = get(frame, "area")
            GetUIPanelWidth(frame)
            for i = #open, 1, -1 do
                local o = open[i]
                if o ~= frame and o:IsShown() then
                    GetUIPanelWidth(o)
                    if get(o, "area") == area then table.remove(open, i); o:Hide() end
                end
            end
            open[#open + 1] = frame
            frame:Show()
        end)
        if clean then stub.inSecure = stub.inSecure - 1 end
        clean = nil
        if not ok then error(err, 0) end
    end
    -- On UI_SCALE_CHANGED the game puts every open panel back to scale 1, or
    -- smaller if it no longer fits (EventImplementation.lua HandleUiScaleChanged,
    -- FrameUtil.UpdateScaleForFitSpecific). It goes through the panel delegate,
    -- so the global UpdateUIPanelPositions isn't called on the way.
    _G.UpdateScaleForFitForOpenPanels = function()
        local ui = _G.UIParent
        for _, o in ipairs(open) do
            if o:IsShown() then
                o:SetScale(1)
                local h, v = ui:GetWidth() / o:GetWidth(), ui:GetHeight() / o:GetHeight()
                if h < 1 or v < 1 then o:SetScale(math.min(h, v)) end
            end
        end
    end
    local events = CreateFrame("Frame")
    events:RegisterEvent("UI_SCALE_CHANGED")
    events:SetScript("OnEvent", function() _G.UpdateScaleForFitForOpenPanels() end)
end
_G.EnumerateFrames = function(prev)
    local i = prev and frameIndex[prev] or 0
    return frames[i + 1]
end

-- A parent's children in creation order. Scanning all ~30000 widgets per call
-- used to be a big part of the sweeps' time.
local function byAge(a, b) return frameIndex[a] < frameIndex[b] end
function stub.Children(parent, keep, into)
    local out = into or {}
    for w in pairs(kids[parent] or {}) do
        local i = frameIndex[w]
        if i and frames[i] == w and w.__parent == parent and (keep == nil or keep(w)) then out[#out + 1] = w end
    end
    table.sort(out, byAge)
    return out
end

function stub.ShownCount(list)
    local shown = 0
    for _, widget in ipairs(list or {}) do
        if widget:IsShown() then shown = shown + 1 end
    end
    return shown
end

-- The keys the reveal handlers answer, plus a test lead's.
function stub.RevealKeys(ns)
    return { "test.lead", ns.Personal.KEY, "unitframes.party", "unitframes.raid", ns.Raid.SpotKey(20), ns.Raid.SpotKey(40) }
end
-- A Line is a region too (SimpleLine: frame:GetRegions returns the lines made on it).
local REGIONS = { Texture = true, FontString = true, MaskTexture = true, Line = true }
local function isRegion(w) return REGIONS[w.__type] == true end
local function isFrame(w) return not REGIONS[w.__type] end
-- The game hands these back as plain values, with no table behind them, so the
-- fake game fills one scratch list and unpacks it at once: tests that count
-- garbage see only Daylight UI's.
local scratchKids = {}
local function unpackKids(parent, keep)
    for i = #scratchKids, 1, -1 do scratchKids[i] = nil end
    local list = stub.Children(parent, keep, scratchKids)
    return unpack(list, 1, #list)
end
local function countKids(parent, keep)
    for i = #scratchKids, 1, -1 do scratchKids[i] = nil end
    return #stub.Children(parent, keep, scratchKids)
end
function Widget:GetNumRegions() return countKids(self, isRegion) end
function Widget:GetRegions() return unpackKids(self, isRegion) end
function Widget:GetChildren() return unpackKids(self, isFrame) end
function Widget:GetNumChildren() return countKids(self, isFrame) end

function Widget:GetObjectType() return self.__type end
function Widget:IsObjectType(t) return self.__type == t or (t == "Button" and self.__type == "CheckButton") end
function Widget:GetName() return self.__name end
function Widget:GetParent() return self.__parent end
-- Secure mode (stub.secure, used by the action bar tests). A protected frame
-- refuses changes in combat the way the client blocks them, unless secure code
-- makes them (a state driver or a snippet, stub.inSecure) or the handlers of the
-- combat-start event do (PLAYER_REGEN_DISABLED fires just before the lockdown,
-- stub.enteringCombat).
-- As in the client, a frame holding a protected frame anywhere under it is
-- protected too. Seen in game: a secure button inside the bag blocked the bag's
-- own close in a fight, and the minimap's SetParent was blocked the same way.
-- A frame a protected frame hangs from is protected too (the client's anchor
-- family). Seen in game: the game's profession window pinned to Daylight UI's blocked
-- that window's Hide in a fight. hangers[rel] = the frames anchored to rel.
local hangers = setmetatable({}, { __mode = "k" })
local function protectedTree(w, seen)
    if rawget(w, "__protected") then return true end
    seen = seen or {}
    if seen[w] then return false end
    seen[w] = true
    local s = kids[w]
    if s then for c in pairs(s) do if protectedTree(c, seen) then return true end end end
    local h = hangers[w]
    if h then
        for a in pairs(h) do
            local still = false
            for _, pt in ipairs(rawget(a, "__points") or {}) do if pt[2] == w then still = true end end
            if still and protectedTree(a, seen) then return true end
        end
    end
    return false
end
stub.ProtectedTree = protectedTree
local function guard(self, what)
    if stub.secure and stub.combat and not stub.enteringCombat and (stub.inSecure or 0) == 0 and protectedTree(self) then
        error("ADDON_ACTION_BLOCKED: " .. what .. " on " .. tostring(self.__name or self.__type), 3)
    end
end
function Widget:SetParent(p)
    guard(self, "SetParent")
    adopt(self, p)
    self.__parent = p
    -- Like the client, a new parent puts the frame one level above it, whatever
    -- level it had before.
    if type(p) == "table" and type(rawget(p, "__level")) == "number" and rawget(self, "__level") ~= nil then
        self.__level = p.__level + 1
    end
    if type(p) == "table" and rawget(p, "__inAura") then self.__inAura = p.__inAura end
end
-- Like the client, OnShow and OnHide run when a frame's visibility changes,
-- whether from its own Show/Hide while its parents are shown or from a parent
-- showing or hiding (every shown frame under it, all the way down).
local function parentsShown(self)
    local p = rawget(self, "__parent")
    while p do
        if not rawget(p, "__shown") then return false end
        p = rawget(p, "__parent")
    end
    return true
end
local function cascade(self, script)
    local s = kids[self]
    if not s then return end
    for w in pairs(s) do
        if rawget(w, "__shown") then
            local scripts = rawget(w, "__scripts")
            local fn = scripts and scripts[script]
            if fn then fn(w) end
            cascade(w, script)
        end
    end
end
function Widget:Show()
    guard(self, "Show")
    -- As in the client, a tooltip's Show resets its alpha to 1 whether it was
    -- already shown or not. In game this undid a mute and a fade-in set from OnShow.
    if self.__type == "GameTooltip" then self.__alpha = 1 end
    local was = self.__shown
    self.__shown = true
    if self.__type == "GameTooltip" then stub.SizeTooltip(self) end
    if not was and parentsShown(self) then
        if self.__scripts.OnShow then self.__scripts.OnShow(self) end
        cascade(self, "OnShow")
    end
end
function Widget:Hide()
    guard(self, "Hide")
    local was = self.__shown
    if was and (rawget(self, "__inDragStop") or 0) > 0 then
        error("a frame hid itself inside its own OnDragStop: in game that stops WorldFrame drawing (nameplates vanish)", 2)
    end
    self.__shown = false
    if was and parentsShown(self) then
        if self.__scripts.OnHide then self.__scripts.OnHide(self) end
        cascade(self, "OnHide")
        -- Like the client, an edit box that can no longer be seen loses the keyboard.
        local box = stub.focus
        if box and not box:IsVisible() then box:ClearFocus() end
    end
end
function Widget:SetShown(v) if v then self:Show() else self:Hide() end end
function Widget:IsShown() return self.__shown end
-- Visible: shown, and every parent shown (UIParent always is).
function Widget:IsVisible()
    local f = self
    while f do
        if not f.__shown then return false end
        f = f.__parent
    end
    return true
end
function Widget:IsProtected() return protectedTree(self) end
function Widget:IsForbidden() return self.__forbidden == true end
-- A frame inside a client aura button has secret aspects (its shown state is
-- secret), so the client refuses a show or hide handler on it, even while the
-- button is being created. The game's error: "Frame:SetScript(): Cannot assign
-- script handler for 'onshow' (blocked by secret aspects)". HookScript too, on
-- the button itself: "Button:HookScript(): Cannot assign script handler for
-- 'onhide' (blocked by secret aspects)".
local SECRET_ASPECT_SCRIPTS = { OnShow = "onshow", OnHide = "onhide" }
local function refuseSecretAspect(self, h, how)
    if rawget(self, "__inAura") and SECRET_ASPECT_SCRIPTS[h] and rawget(self, "__type") ~= "AnimationGroup" then
        error(string.format("Frame:%s(): Cannot assign script handler for '%s' (blocked by secret aspects)",
            how, SECRET_ASPECT_SCRIPTS[h]), 3)
    end
end
-- A frame that hides itself inside its own OnDragStop makes the client stop
-- drawing every region and frame sitting straight on a top-level frame
-- (WorldFrame: nameplates, speech bubbles) until that frame is hidden and shown.
-- Seen in game: any frame, secure or not, with or without anything on the
-- cursor, wherever it's dropped, from the second time on. Hiding its parent, or
-- hiding it a frame later, is fine. The client gives no error, so the fake game
-- raises one: OnDragStop handed out by GetScript marks the frame while it runs.
local function dragStopOf(self, fn)
    local w = rawget(self, "__dragStop")
    if w and w.fn == fn then return w.call end
    local call = function(f, ...)
        local depth = rawget(f, "__inDragStop") or 0
        rawset(f, "__inDragStop", depth + 1)
        local ok, err = pcall(fn, f, ...)
        rawset(f, "__inDragStop", depth)
        if not ok then error(err, 0) end
    end
    rawset(self, "__dragStop", { fn = fn, call = call })
    return call
end
function Widget:SetScript(h, fn)
    refuseSecretAspect(self, h, "SetScript")
    -- A drag stop read back with GetScript and set again keeps its own function.
    local w = h == "OnDragStop" and rawget(self, "__dragStop")
    if w and fn == w.call then fn = w.fn end
    self.__scripts[h] = fn
    if fn then noteUpdater(self, h) end
    -- A hover script turns a frame's clicks back on (seen in game on the map pins),
    -- so SetMouseClickEnabled(false) has to come after it.
    if fn and (h == "OnEnter" or h == "OnLeave") and self.__clicks == false then self.__clicks = true end
end
function Widget:GetScript(h)
    local fn = self.__scripts[h]
    if h == "OnDragStop" and type(fn) == "function" then return dragStopOf(self, fn) end
    return fn
end
function Widget:HookScript(h, fn)
    -- The game: "Usage: local success = self:HookScript(scriptTypeName, script [, bindingType])"
    if type(fn) ~= "function" then
        error("bad argument #3 to '?' (Usage: local success = self:HookScript(scriptTypeName, script [, bindingType]))", 2)
    end
    refuseSecretAspect(self, h, "HookScript")
    local prev = self.__scripts[h]
    local both = function(...) if prev then prev(...) end stub.Hooked(fn, ...) end
    -- Kept on the frame. A weak table here would keep every world alive, since
    -- LuaJIT's weak keys aren't ephemerons and fn reaches the frame.
    local parts = rawget(self, "__hookParts") or {}
    rawset(self, "__hookParts", parts)
    parts[both] = { prev, fn }
    self.__scripts[h] = both
    noteUpdater(self, h)
end
-- The client errors on an event it doesn't have ("Attempt to register unknown
-- event"), and a loop over a list then stops there, leaving the rest unregistered.
-- Addon code is held to the game's event docs; tests and the game's own code may
-- use names of their own.
local function checkEvent(e)
    if stub.unknownEvents[e] then error("Attempt to register unknown event \"" .. e .. "\"", 3) end
    local docs = stub.docEvents
    if not docs or docs[e] or (stub.inGame or 0) > 0 then return end
    local src = debug.getinfo(3, "S").source or ""
    if src:find("tests[/\\]") then return end
    error("Attempt to register unknown event \"" .. tostring(e) .. "\"", 3)
end
-- Each registration keeps the count of registrations so far, so an event being handed
-- out can pass over frames that joined after it started (stub.FireEvent).
local registrations = 0
local function registered(self, e)
    if not self.__events[e] then registrations = registrations + 1; self.__events[e] = registrations end
end
function Widget:RegisterEvent(e) checkEvent(e); registered(self, e); listen(self, e) end
-- stub.UnitEventsKeepPlayer(): a guess about the client, not seen in game, off
-- unless a test turns it on (until the next stub.Reset). A unit event registered
-- for a party or raid token keeps following the player who held that token
-- when it was registered, so after a roster shuffle a frame still on "raid5"
-- hears the player who moved up to "raid4" and not the one who moved onto
-- "raid5". A battleground report fit it: incoming heals went missing on raid
-- tiles as people left, and a sort change (every tile gets a new token, so
-- registers again) brought them back. Other tokens (target, focus, player)
-- follow whoever they name, as the target frame, never registered again,
-- shows. keepPlayers notes who held each group token at registration.
local KEPT_TOKENS = { "^raid%d", "^party%d", "^raidpet%d", "^partypet%d" }
local function keepPlayers(w, e, ...)
    local kept = rawget(w, "__unitWho")
    if not kept then kept = {}; w.__unitWho = kept end
    local who = {}
    for i = 1, select("#", ...) do
        local u = select(i, ...)
        if type(u) == "string" then
            for _, p in ipairs(KEPT_TOKENS) do
                if u:find(p) then who[i] = stub.units[u]; break end
            end
        end
    end
    kept[e] = who
end
function stub.UnitEventsKeepPlayer()
    stub.unitEventsKeepPlayer = true
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function() stub.unitEventsKeepPlayer = nil end
end
function Widget:RegisterUnitEvent(e, ...)
    checkEvent(e)
    registered(self, e)
    listen(self, e)
    self.__unitEvents[e] = { ... }
    if stub.unitEventsKeepPlayer then keepPlayers(self, e, ...) end
end
function Widget:UnregisterEvent(e) self.__events[e] = nil; self.__unitEvents[e] = nil end
function Widget:UnregisterAllEvents() self.__events = {}; self.__unitEvents = {} end
function Widget:IsEventRegistered(e) return self.__events[e] ~= nil end
function Widget:SetIgnoreParentAlpha(on) self.__ignoreParentAlpha = on and true or false end
function Widget:IsIgnoringParentAlpha() return self.__ignoreParentAlpha == true end
function Widget:SetSize(w, h) guard(self, "SetSize"); self.__w, self.__h = w, h end
function Widget:SetWidth(w) guard(self, "SetWidth"); self.__w = w end
function Widget:SetHeight(h) guard(self, "SetHeight"); self.__h = h end
-- A tooltip whose lines show a secret has secret anchoring, so its size reads
-- back secret too (GetWidth/GetHeight are "SecretWhenAnchoringSecret").
-- A frame holding secrets gives everything anchored to it secret anchoring
-- too: its sizes, points and text widths read back secret. The fake game
-- doesn't follow anchors, so a test marks a widget with stub.HeldSecret.
function stub.HeldSecret(w, on) w.__heldSecret = on ~= false or nil end
-- One that only hangs on such a frame: its own ClearAllPoints lets go of it.
function stub.AnchoredSecret(w) w.__anchoredSecret = true end

-- The game's color picker (Blizzard_ColorPickerFrame ColorPickerFrame.lua), as
-- ColorPickerFrame. Its wheel's OnColorSelect calls swatchFunc then
-- opacityFunc, and SetupColorPickerAndShow sets the wheel to the starting
-- color (SetColorRGB) after taking the new swatchFunc, so opening it calls
-- that too (the widget firing OnColorSelect for a scripted SetColorRGB is a
-- guess). Okay calls both again, then hides; Cancel calls cancelFunc.
-- cp:Move(r, g, b) is a step of a drag on the wheel.
function stub.ColorPicker()
    local cp = CreateFrame("Frame", "ColorPickerFrame", UIParent)
    cp:Hide()
    local color, alpha = { 1, 1, 1 }, 1
    local function selected()
        if cp.swatchFunc then cp.swatchFunc() end
        if cp.opacityFunc then cp.opacityFunc() end
    end
    function cp:GetColorRGB() return color[1], color[2], color[3] end
    function cp:GetColorAlpha() return alpha end
    function cp:SetupColorPickerAndShow(info)
        self.swatchFunc, self.opacityFunc, self.cancelFunc = info.swatchFunc, info.opacityFunc, info.cancelFunc
        self.previousValues = { r = info.r, g = info.g, b = info.b, a = info.opacity }
        alpha = info.opacity or 1
        color = { info.r, info.g, info.b }
        selected()
        self:Show()
    end
    function cp:Move(r, g, b)
        color = { r, g, b }
        selected()
    end
    function cp:Okay()
        self.swatchFunc()
        if self.opacityFunc then self.opacityFunc() end
        self:Hide()
    end
    function cp:Cancel()
        if self.cancelFunc then self.cancelFunc(self.previousValues) end
        self:Hide()
    end
    _G.ColorPickerFrame = cp
    return cp
end
function Widget:GetWidth()
    if rawget(self, "__tipSecret") or rawget(self, "__heldSecret") then return stub.Secret(self.__w or 0) end
    return self.__w or 0
end
function Widget:GetHeight()
    if rawget(self, "__tipSecret") or rawget(self, "__heldSecret") then return stub.Secret(self.__h or 0) end
    return self.__h or 0
end
-- Tooltip sizing like the client's (FrameAPITooltipDocumentation, the game's
-- GameTooltip.lua): padding and a minimum width are kept on the tooltip, the
-- game's own OnShow and OnHide clear the padding (GameTooltip_CalculatePadding,
-- ClearPadding), and SetPadding resizes a shown tooltip at once. A test opts a
-- tooltip into being sized from its lines with stub.TooltipSizes(tip): Show then
-- sizes it to its widest line and its line count, plus TIP_EDGE on each side,
-- at least its minimum width, plus the padding.
stub.TIP_EDGE, stub.TIP_LINE, stub.TIP_SPACING = 10, 12, 2
function Widget:SetPadding(r, b, l, t)
    self.__pad = { r or 0, b or 0, l or 0, t or 0 }
    if self.__shown then stub.SizeTooltip(self) end
end
function Widget:GetPadding()
    local p = self.__pad or { 0, 0, 0, 0 }
    return p[1], p[2], p[3], p[4]
end
function Widget:ClearPadding() self:SetPadding(0, 0, 0, 0) end
function Widget:SetMinimumWidth(w, force) self.__minWidth, self.__minForced = w, force == true end
function Widget:GetMinimumWidth() return self.__minWidth or 0, self.__minForced == true end
function stub.TooltipSizes(tip) tip.__sizes = true end
function stub.SizeTooltip(tip)
    if not rawget(tip, "__sizes") or type(tip.NumLines) ~= "function" then return end
    local name, n = tip:GetName(), tip:NumLines()
    local widest, secret = 0, false
    for i = 1, n do
        local w = 0
        for _, side in ipairs({ "Left", "Right" }) do
            local fs = _G[name .. "Text" .. side .. i]
            local t = fs and rawget(fs, "__text")
            if isSecret(t) then secret = true
            elseif type(t) == "string" and t ~= "" then w = w + #t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") * 7 + (side == "Right" and 20 or 0) end
        end
        widest = math.max(widest, w)
    end
    local pad = tip.__pad or { 0, 0, 0, 0 }
    local inside = tip.__minForced and (tip.__minWidth or 0) or math.max(widest, tip.__minWidth or 0)
    tip.__w = inside + 2 * stub.TIP_EDGE + pad[1] + pad[3]
    tip.__h = n * stub.TIP_LINE + math.max(0, n - 1) * stub.TIP_SPACING + 2 * stub.TIP_EDGE + pad[2] + pad[4]
    tip.__tipSecret = secret or nil
end
-- A resizable frame's limits as set. The client returns 0s before any are set.
function Widget:SetResizeBounds(a, b, c, d) self.__bounds = { a, b, c, d } end
function Widget:GetResizeBounds()
    local r = self.__bounds or {}
    return r[1] or 0, r[2] or 0, r[3] or 0, r[4] or 0
end
function Widget:GetSize()
    if rawget(self, "__tipSecret") or rawget(self, "__heldSecret") then
        return stub.Secret(self.__w or 0), stub.Secret(self.__h or 0)
    end
    return self.__w or 0, self.__h or 0
end
function Widget:ClearAllPoints() guard(self, "ClearAllPoints"); self.__points, self.__anchoredSecret = {}, nil end
-- Whether r is target or hangs off it, however far down the chain. It runs on every
-- SetPoint, so it makes no garbage: a region already looked at in this walk is
-- marked with the walk's number instead of going in a table of its own.
local walkOf, walkNumber = setmetatable({}, { __mode = "k" }), 0
local function hangsOff(r, target, walk)
    if r == target then return true end
    if walkOf[r] == walk then return false end
    walkOf[r] = walk
    local points = rawget(r, "__points")
    if points then
        for i = 1, #points do
            local to = points[i][2]
            if type(to) == "table" and hangsOff(to, target, walk) then return true end
        end
    end
    return false
end
-- The client refuses to anchor a frame to an aura container that has aura
-- groups, unless the frame opts out of untrusted layout scripts (or is such
-- a container itself, already carrying the same aspect).
local function checkAnchor(self, rel)
    if type(rel) == "table" and rawget(rel, "__untrusted") and not rawget(self, "__untrusted")
        and not (self.__template and string.find(self.__template, "DisableUntrustedLayoutScriptsTemplate", 1, true)) then
        error("Frame:SetPoint(): Anchoring disallowed as dependent object would inherit forbidden aspects: UntrustedLayoutScriptExecution")
    end
    -- Nothing may hang off itself, or off something that already hangs off it, however
    -- far down the chain (seen in game).
    if type(rel) == "table" then
        walkNumber = walkNumber + 1
        if hangsOff(rel, self, walkNumber) then
            error("Action[SetPoint] failed because[Cannot anchor to " .. (rel == self and "itself" or "a region dependent on it")
                .. "]: attempted from: " .. tostring(self.__name or self.__type) .. ":SetPoint.", 3)
        end
    end
    -- A protected frame can't hang off a region (a text or texture), even
    -- through frames in between: "Cannot anchor protected frames to regions".
    -- Seen in game with the bank's buy button laid over a button anchored to a text.
    if rawget(self, "__protected") then
        local seen, walk = {}, nil
        walk = function(r)
            if type(r) ~= "table" or seen[r] then return end
            seen[r] = true
            if isRegion(r) then
                error("Action[SetPoint] failed because[Cannot anchor protected frames to regions]: attempted from: "
                    .. tostring(self.__name or self.__type), 4)
            end
            for _, pt in ipairs(rawget(r, "__points") or {}) do
                local to = pt[2]
                if type(to) == "table" then walk(to) end
            end
        end
        walk(rel)
    end
end
function Widget:SetPoint(point, rel, ...)
    guard(self, "SetPoint")
    -- As in game: the point itself is required.
    if type(point) ~= "string" then
        error('Usage: ("point" [, region or nil] [, "relativePoint"] [, offsetX, offsetY]', 2)
    end
    if type(rel) == "table" then
        checkAnchor(self, rel)
        local hung = hangers[rel]
        if not hung then hung = setmetatable({}, { __mode = "k" }); hangers[rel] = hung end
        hung[self] = true
    end
    -- As in game: setting a point the frame already has replaces it in place.
    local points = self.__points
    for i = 1, #points do
        if points[i][1] == point then points[i] = { point, rel, ... }; return end
    end
    points[#points + 1] = { point, rel, ... }
end
function Widget:SetAllPoints(rel)
    guard(self, "SetAllPoints")
    checkAnchor(self, rel)
    self.__points = { { "ALL", rel or self.__parent } }
end
function Widget:GetNumPoints() return #self.__points end
-- A tooltip remembers how it was owned (GameTooltip:SetOwner/GetAnchorType).
-- Tests that need the owner or the clear on a new owner define their own.
function Widget:SetOwner(owner, anchor) self.__anchorType = anchor end
function Widget:GetAnchorType() return self.__anchorType end
-- GetPoint is "SecretWhenAnchoringSecret" in the API docs. Once a text shows a
-- secret value its anchoring is secret and the offsets come back secret. This
-- caused a player's error: arithmetic on a secret number when nudging health text.
function Widget:GetPoint(i)
    local p = self.__points[i or 1]
    if not p then return end
    if self.__secretAnchoring or rawget(self, "__heldSecret") then
        return p[1], p[2], p[3], stub.Secret(p[4] or 0), stub.Secret(p[5] or 0)
    end
    return unpack(p, 1, 5)
end
function Widget:GetCenter() if self.__center then return self.__center[1], self.__center[2] end end
-- A nameplate is a restricted region: the client refuses to say where it is
-- ("Can't measure restricted regions", seen in game), and the same goes for
-- any frame anchored to one, however far down the chain. Anchoring to it is
-- allowed. A test marks the game's plate with stub.RestrictRegion.
function stub.RestrictRegion(w) w.__restrictedRegion = true end
local function measureRestricted(w, depth)
    if rawget(w, "__restrictedRegion") then return true end
    if depth > 20 then return false end
    for _, p in ipairs(rawget(w, "__points") or {}) do
        local rel = p[2]
        if type(rel) == "table" and measureRestricted(rel, depth + 1) then return true end
    end
    return false
end
function Widget:IsAnchoringRestricted() return measureRestricted(self, 0) end
for _, name in ipairs({ "GetCenter", "GetLeft", "GetRight", "GetTop", "GetBottom", "GetRect", "GetScaledRect" }) do
    local own = rawget(Widget, name)
    Widget[name] = function(self, ...)
        if measureRestricted(self, 0) then
            error("Frame:" .. name .. "(): Action[FrameMeasurement] failed because[Can't measure restricted regions]", 2)
        end
        if own then return own(self, ...) end
    end
end
function Widget:SetScale(s) guard(self, "SetScale"); self.__scale = s end
function Widget:GetScale() return self.__scale end
-- A frame set to ignore its parent's scale has only its own, as in the client.
function Widget:SetIgnoreParentScale(v) self.__ignoreScale = v and true or false end
function Widget:IsIgnoringParentScale() return self.__ignoreScale == true end
function Widget:GetEffectiveScale()
    if rawget(self, "__ignoreScale") then return self.__scale end
    local p = self.__parent
    return self.__scale * (p and p:GetEffectiveScale() or 1)
end
function Widget:SetID(id) self.__id = id end
function Widget:GetID() return self.__id or 0 end
function Widget:SetFrameLevel(l) self.__level = l end
function Widget:SetFrameStrata(s) self.__strata = s end
-- A frame without its own strata takes its parent's, like the client.
function Widget:GetFrameStrata()
    local strata = rawget(self, "__strata")
    if strata then return strata end
    local p = rawget(self, "__parent")
    if p and p.GetFrameStrata then return p:GetFrameStrata() end
    return nil
end
function Widget:GetFrameLevel() return self.__level end
-- Whether a draws over b (and takes the mouse first) where they overlap. A frame
-- made with frameBuffer="true" (the world map, Blizzard_WorldMap.xml) is drawn as
-- one picture at its own strata and level: the strata and level of a piece inside
-- only count against its other pieces, never against a frame outside.
local STRATA = { WORLD = 0, BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5,
    FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
function stub.DrawnOver(a, b)
    local function buffers(f)
        local out = {}
        while f do
            if rawget(f, "__frameBuffer") then table.insert(out, 1, f) end
            f = rawget(f, "__parent")
        end
        return out
    end
    local inA, inB, i = buffers(a), buffers(b), 1
    while inA[i] and inA[i] == inB[i] do i = i + 1 end
    a, b = inA[i] or a, inB[i] or b
    local sa, sb = STRATA[a:GetFrameStrata() or "MEDIUM"], STRATA[b:GetFrameStrata() or "MEDIUM"]
    if sa ~= sb then return sa > sb end
    return (a:GetFrameLevel() or 0) > (b:GetFrameLevel() or 0)
end
-- Raise puts a frame on top of every other frame in its strata, as in the client
-- (whose frame levels stop at 10000).
function Widget:Raise()
    local strata, top = self:GetFrameStrata(), 0
    for i = 1, #frames do
        local w = frames[i]
        local level = rawget(w, "__level")
        -- The strata is the slow part, so only a higher frame is asked for it.
        if type(level) == "number" and level > top and w ~= self and w:GetFrameStrata() == strata then top = level end
    end
    local was = self.__level or 0
    self.__level = math.min(10000, math.max(was, top + 1))
    -- The client moves the children with it, and one set below its parent (a
    -- shell's background) comes up to just above it: seen in game, the card's
    -- background then drew over its own buttons.
    local delta = self.__level - was
    if delta == 0 then return end
    local function lift(f)
        for _, child in ipairs({ f:GetChildren() }) do
            if type(child.__level) == "number" then
                child.__level = math.max(child.__level + delta, f.__level + 1)
            end
            lift(child)
        end
    end
    lift(self)
end
-- In secure mode an attribute change runs what the client would run: the frame's
-- _onstate-<name> snippet for a "state-<name>" attribute, and its OnAttributeChanged.
-- An attribute written outside secure code keeps the writer's taint, as a field
-- would (stub.Mark on the frame's attribute table): the game code that later
-- reads it runs tainted from there on.
local function markAttr(self, k)
    if (stub.inSecure or 0) == 0 then stub.Mark(self.__attrs, k, "DaylightUI") end
end
function Widget:SetAttribute(k, v)
    guard(self, "SetAttribute")
    self.__attrs[k] = v
    markAttr(self, k)
    -- The game runs OnAttributeChanged on every SetAttribute; the state
    -- snippets only run in the secure world (stub.secure).
    if stub.secure then
        local state = type(k) == "string" and string.match(k, "^state%-(.+)$")
        local code = state and self.__attrs["_onstate-" .. state]
        if type(code) == "string" then stub.RunSnippet(self, code, { stateid = state, newstate = v }) end
    end
    local fn = self.__scripts.OnAttributeChanged
    if fn then fn(self, k, v) end
end
-- Same, without OnAttributeChanged or a state snippet. The frame's own handler
-- never runs, so a game button's Update doesn't run under addon taint.
function Widget:SetAttributeNoHandler(k, v)
    guard(self, "SetAttributeNoHandler")
    self.__attrs[k] = v
    markAttr(self, k)
end
-- With three arguments (prefix, name, suffix) this looks the attribute up the way
-- the secure templates read a click's "type" or "spell" (SecureButton_GetModifiedAttribute):
-- the exact name, then "*" for the modifiers, then "*" for the button, then both,
-- then the bare name.
function Widget:GetAttribute(k, name, suffix)
    if name == nil then return self.__attrs[k] end
    local a = self.__attrs
    local v = a[k .. name .. suffix]
    if v == nil then v = a["*" .. name .. suffix] end
    if v == nil then v = a[k .. name .. "*"] end
    if v == nil then v = a["*" .. name .. "*"] end
    if v == nil then v = a[name] end
    return v
end
function Widget:StartMoving() self.__moving = true end
function Widget:SetClampedToScreen(v) self.__clamped = v and true or false end
function Widget:IsClampedToScreen() return self.__clamped == true end
-- The part of the frame the screen keeps in view: insets into its own rect
-- (left and bottom positive, right and top negative let that much hang off).
function Widget:SetClampRectInsets(l, r, t, b) self.__clampInsets = { l, r, t, b } end
function Widget:GetClampRectInsets()
    local c = self.__clampInsets or { 0, 0, 0, 0 }
    return c[1], c[2], c[3], c[4]
end
function Widget:StopMovingOrSizing() self.__moving = false end
function Widget:CreateTexture(name, layer, _, sublevel)
    local t = new("Texture", name, self)
    t.__layer, t.__sublevel = layer, sublevel
    return t
end
function Widget:SetDrawLayer(layer, sublevel) self.__layer, self.__sublevel = layer, sublevel end
function Widget:GetDrawLayer() return self.__layer or "ARTWORK", self.__sublevel or 0 end
function Widget:CreateFontString(name, layer)
    local t = new("FontString", name, self)
    t.__layer = layer
    return t
end
-- Line (SimpleLineAPIDocumentation): its two ends, each a point on a region.
function Widget:CreateLine(name, layer, _, sublevel)
    local t = new("Line", name, self)
    t.__layer, t.__sublevel = layer, sublevel
    return t
end
-- The client refuses a line that ends on one of its nameplates (seen in game:
-- "Line:SetEndPoint()(): Not allowed to depend on NamePlate8"). A texture
-- pinned to a plate with SetPoint is allowed.
local function lineEnd(self, method, point, rel, x, y)
    local name = type(rel) == "table" and type(rel.GetName) == "function" and rel:GetName() or nil
    if type(name) == "string" and name:find("^NamePlate%d+$") then
        error(string.format("Line:%s()(): Not allowed to depend on %s", method, name), 3)
    end
    return { point, rel, x or 0, y or 0 }
end
function Widget:SetStartPoint(point, rel, x, y) self.__start = lineEnd(self, "SetStartPoint", point, rel, x, y) end
function Widget:SetEndPoint(point, rel, x, y) self.__end = lineEnd(self, "SetEndPoint", point, rel, x, y) end
function Widget:GetStartPoint() local p = self.__start or {} return p[1], p[2], p[3], p[4] end
function Widget:GetEndPoint() local p = self.__end or {} return p[1], p[2], p[3], p[4] end
function Widget:SetThickness(n) self.__thickness = n end
function Widget:GetThickness() return self.__thickness or 1 end
-- Texture
-- One picture at a time: an atlas replaces a color texture and the reverse.
function Widget:SetAtlas(a) self.__atlas = a; self.__texture = nil; self.__color = nil end
function Widget:GetAtlas() return self.__atlas end
function Widget:SetTexCoord(...) self.__texCoord = { ... } end
function Widget:GetTexCoord() return unpack(self.__texCoord or { 0, 0, 0, 1, 1, 0, 1, 1 }) end
-- Takes a secret cell, as in game; a missing one (plain or secret) errors.
-- __sheet = { rows, cols, cellWidth, cellHeight }. Seen in game on a 1024 sheet
-- of 256-pixel cells: without the cell size it drew the whole sheet (__wholeSheet).
function Widget:SetSpriteSheetCell(cell, rows, cols, cellW, cellH)
    local v = isSecret(cell) and rawget(cell, "__value") or cell
    if type(v) ~= "number" then error("SetSpriteSheetCell: bad cell", 2) end
    self.__cell, self.__sheet = cell, { rows, cols, cellW, cellH }
    self.__wholeSheet = cellW == nil or cellH == nil
end
function Widget:SetBlendMode(m) self.__blend = m end
function Widget:GetBlendMode() return self.__blend or "BLEND" end
function Widget:SetColorTexture(r, g, b, a) self.__color = { r, g, b, a }; self.__atlas = nil end
-- Like the client, a plain vertex color sets every corner, so a gradient set
-- before it is gone.
-- A texture has one alpha. SetVertexColor's 4th value and SetAlpha write the
-- same number, so the later call wins: a light "switched off" with a clear vertex
-- color and then SetAlpha(1) is fully on (this made nameplate cast bars white in
-- game). Tests opt in with stub.AlphaRule since older tests read SetAlpha's own value.
function Widget:SetVertexColor(r, g, b, a)
    self.__vertex = { r, g, b, a }; self.__gradient = nil
    self.__vertexFromBoolean = nil
    self.__vertexAlpha = stub.AlphaRule and rawget(self, "__type") == "Texture" and a or nil
end
-- The same one alpha reads back as the vertex color's 4th value, so a texture
-- hidden with SetAlpha(0) reports a clear vertex color (BackdropTemplateMixin's
-- GetBackdropColor is its Center's GetVertexColor). Under stub.AlphaRule.
function Widget:GetVertexColor()
    local v = self.__vertex or {}
    local a = v[4] or 1
    if stub.AlphaRule and rawget(self, "__type") == "Texture" then
        a = self.__vertexAlpha
        if a == nil then a = self.__alpha or v[4] or 1 end
    end
    return v[1] or 1, v[2] or 1, v[3] or 1, a
end
function Widget:SetRotation(r) self.__rotation = r end
function Widget:SetDesaturated(v) self.__desaturated = v and true or false end
function Widget:SetDesaturation(v) self.__desaturation = v; self.__desaturated = v ~= 0 end
function Widget:GetDesaturation() return self.__desaturation or (self.__desaturated and 1 or 0) end
function Widget:IsDesaturated() return self.__desaturated == true end
-- Like the client: both ends must be color objects (CreateColor), whose r, g, b
-- fields it reads; a plain { r, g, b } list errors with the game's message.
function Widget:SetGradient(o, a, b)
    local function color(c) return type(c) == "table" and type(c.r) == "number" and type(c.g) == "number" and type(c.b) == "number" end
    if not color(a) then error("bad argument #2 to 'SetGradient' (Usage: self:SetGradient(orientation, minColor, maxColor))", 2) end
    if not color(b) then error("bad argument #3 to 'SetGradient' (Usage: self:SetGradient(orientation, minColor, maxColor))", 2) end
    self.__gradient = { o, a, b }
end
-- Like the client, the color it picks really lands (true -> t, false -> f),
-- and a plain SetVertexColor afterwards replaces it.
function Widget:SetVertexColorFromBoolean(v, t, f)
    local c = stub.Plain(v) and t or f
    if type(c) == "table" and type(c.r) == "number" then self:SetVertexColor(c.r, c.g, c.b, c.a) end
    self.__vertexFromBoolean = { v, t, f }
end
-- FontString
function Widget:SetFont(path, size, flags, extra)
    -- SimpleHTML:SetFont(textType, fontFile, height [, flags])
    if rawget(self, "__type") == "SimpleHTML" and type(size) == "string" then
        self.__tagFont = self.__tagFont or {}
        self.__tagFont[path] = { size, flags, extra }
        return
    end
    self.__font = { path, size, flags }
end
-- Like the client, a text given a font object reads that object's font back
-- until it gets its own (SetFont), and a new font object replaces that.
function Widget:GetFont()
    local f = self.__font
    if f then return f[1], f[2], f[3] end
    local obj = self.__fontObject
    if type(obj) == "string" then obj = _G[obj] end
    if type(obj) == "table" and obj ~= self and obj.GetFont then return obj:GetFont() end
end
-- SimpleHTML:SetFontObject(textType, font). A FontString takes the font alone.
function Widget:SetFontObject(font, obj)
    if rawget(self, "__type") == "SimpleHTML" and type(font) == "string" then
        self.__fontObject = self.__fontObject or {}
        self.__fontObject[font] = obj
        return
    end
    self.__fontObject = font
    if font ~= nil and rawget(self, "__type") == "FontString" then self.__font = nil end
end
function Widget:GetFontObject() return self.__fontObject end
-- Like the client, an edit box's text change runs its OnTextChanged.
function Widget:SetText(t)
    -- The client refuses text on a FontString with no font yet. Tests opt in with
    -- stub.FontRule because not every fake text sets one.
    if stub.FontRule and rawget(self, "__type") == "FontString" and not self.__font and t ~= nil then
        error("FontString:SetText(): Font not set", 2)
    end
    -- Seen in game: an edit box sometimes holds nothing after SetText of some
    -- chat or error text. Which text does it is unknown, so tests name it with
    -- stub.EditRefuses(text).
    if stub.EditRefuses and rawget(self, "__type") == "EditBox" and type(t) == "string"
        and stub.EditRefuses(t) then t = "" end
    self.__text = t
    self.__plainText = stub.Plain(t)
    self.__secretAnchoring = isSecret(t) or nil
    -- A FontString given a secret keeps a "secret aspect" after it gets plain
    -- text again: its text and width read secret (and its inline icons don't
    -- draw, seen in game) until SetToDefaults. Pooled texts keep it on reuse.
    if isSecret(t) and rawget(self, "__type") == "FontString" then self.__secretAspect = true end
    -- Seen in game: a hidden edit box takes the text but runs no OnTextChanged.
    if rawget(self, "__type") == "EditBox" and not self:IsShown() then return end
    local fn = self.__scripts and self.__scripts.OnTextChanged
    if fn then fn(self, false) end
end
-- Like the client, one edit box has the keyboard at a time: giving it to one
-- takes it from the other, and each runs its focus script.
local function focusScript(box, name)
    local fn = box.__scripts and box.__scripts[name]
    if fn then fn(box) end
end
-- A box that isn't on screen (itself or a parent hidden) doesn't take the
-- keyboard: the chat card's first whisper ignored typing until a second click.
function Widget:SetFocus()
    local was = stub.focus
    if was == self then return end
    if type(self.IsVisible) == "function" and not self:IsVisible() then return end
    stub.focus = self
    if was then focusScript(was, "OnEditFocusLost") end
    focusScript(self, "OnEditFocusGained")
end
function Widget:ClearFocus()
    if stub.focus ~= self then return end
    stub.focus = nil
    focusScript(self, "OnEditFocusLost")
end
function Widget:HasFocus() return stub.focus == self end
-- EditBox:Insert puts text in at the cursor; the fake box's cursor is always at
-- the end. Like the client, it refuses a secret.
function Widget:Insert(text)
    if isSecret(text) then error("bad argument #1 to 'Insert' (secret value)", 2) end
    if type(text) ~= "string" then return end
    self:SetText((self:GetText() or "") .. text)
end
-- A secret alpha gives the frame the secret Alpha aspect (SecretArgumentsAddAspect).
-- No number (nothing passed) errors as in the client.
function Widget:SetAlpha(a)
    if type(a) ~= "number" and not isSecret(a) then
        error("bad argument #1 to 'SetAlpha' (Usage: self:SetAlpha(alpha))", 2)
    end
    self.__alpha = a; self.__vertexAlpha = nil; self.__secretAlpha = isSecret(a) or nil
end
-- How solid a texture looks inside top (a frame above it): 0 when it or a frame
-- between them is hidden. Like the client, a gradient's own colors carry its
-- alpha and SetAlpha on it does nothing, so only a frame around it can fade it
-- (seen in game: a chat glow, a heal's gold and a cast bar's gray all stayed on).
function stub.Drawn(tex, top)
    if type(tex) ~= "table" or not tex:IsShown() then return 0 end
    local g = tex.__gradient
    local a
    if g then a = math.max(g[2].a or 1, g[3].a or 1) else a = stub.Plain(tex:GetAlpha()) or 1 end
    local f = rawget(tex, "__parent")
    while f and f ~= top do
        if not f:IsShown() then return 0 end
        a = a * (stub.Plain(f:GetAlpha()) or 1)
        f = rawget(f, "__parent")
    end
    return a
end
-- Like the client, the alpha it picks really lands (true -> t, false -> f).
function Widget:SetAlphaFromBoolean(v, t, f)
    self.__alphaFromBoolean = { v, t, f }
    if stub.Plain(v) then self:SetAlpha(t or 1) else self:SetAlpha(f or 0) end
    self.__secretAlpha = isSecret(v) or nil
end
function Widget:SetTooltipAnchorPoint(a, x, y) self.__tooltipAnchor = a end
-- The client keeps a list; __dispel is the first, __dispels all of them.
function Widget:AddDispelTypeTexture(tex, opts)
    if type(tex) == "table" then tex.__handed = true end
    self.__dispels = self.__dispels or {}
    self.__dispels[#self.__dispels + 1] = { tex = tex, opts = opts }
    self.__dispel = self.__dispel or self.__dispels[1]
end
-- The client forgets every texture handed to AddDispelTypeTexture (BigWigs and
-- DBM call it before handing a restyled button its textures again).
function Widget:ClearDispelTypeTextures()
    self.__dispels, self.__dispel = nil, nil
end
function Widget:SetHitRectInsets(l, r, t, b) self.__hitRect = { l, r, t, b } end
-- __clickTypes keeps the list: EnableMouse writes __clicks over it.
function Widget:RegisterForClicks(...) self.__clicks = { ... }; self.__clickTypes = { ... } end
function Widget:RegisterForDrag(...) self.__drag = { ... } end
function Widget:SetUnit(u) self.__modelUnit = u end
function Widget:SetCamDistanceScale(s) self.__camScale = s end
-- Like the client, once a frame's alpha came from a secret (SetAlphaFromBoolean
-- with a secret flag), its GetAlpha and that of every region under it read
-- secret. Seen in game with a ready check icon on a range-faded party tile.
function Widget:GetAlpha()
    local va = self.__vertexAlpha      -- the alpha of the vertex color set last is the texture's alpha
    local a = va
    if a == nil then a = self.__alpha or 1 end
    local f = self
    while f do
        if rawget(f, "__secretAlpha") then return isSecret(a) and a or stub.Secret(a) end
        f = rawget(f, "__parent")
    end
    return a
end
-- Its own alpha times every parent's, up to (and including) the first frame
-- that ignores its parents' alpha, as in the client. It needs alpha access
-- (RequiresScriptObjectAlphaAccess, FailureMode ReturnWithError): asked from
-- addon code while the frame or a parent has a secret alpha, it returns
-- nothing at all, so SetAlpha(f:GetEffectiveAlpha()) errors "Usage".
function Widget:GetEffectiveAlpha()
    local a, f = 1, self
    while f do
        if rawget(f, "__secretAlpha") and fromAddon(2) then return end
        if f.__ignoreParentAlpha then break end
        f = f.__parent
    end
    f = self
    while f do
        a = a * (f.__alpha or 1)
        if f.__ignoreParentAlpha then break end
        f = f.__parent
    end
    return a
end
function Widget:SetVertexOffset(i, x, y)
    self.__vertexOffsets = self.__vertexOffsets or {}
    self.__vertexOffsets[i] = { x, y }
end
-- Animation groups record whether they're playing and whether one holds an
-- Alpha animation (__alpha). The client can leave a frame at an alpha
-- animation's start value, so a test can check none runs where a tween owns it.
function Widget:CreateAnimationGroup()
    local g = new("AnimationGroup", nil, self)
    -- Each animation keeps what it was set to, read back by the client's getters.
    g.__anims = {}
    function g:CreateAnimation(kind)
        if kind == "Alpha" then g.__alpha = true end
        local a = new("Animation", nil, self)
        g.__anims[#g.__anims + 1] = a
        function a:GetObjectType() return kind or "Animation" end
        function a:SetDuration(d) self.__duration = d end
        function a:GetDuration() return self.__duration or 0 end
        function a:SetFlipBookFrames(n) self.__frames = n end
        function a:GetFlipBookFrames() return self.__frames or 0 end
        function a:SetFlipBookColumns(n) self.__cols = n end
        function a:GetFlipBookColumns() return self.__cols or 0 end
        function a:SetFlipBookRows(n) self.__rows = n end
        function a:GetFlipBookRows() return self.__rows or 0 end
        -- Read back as the client's getters do (SimpleAnim*APIDocumentation).
        function a:SetTarget(t) self.__target = t end
        function a:GetTarget() return self.__target end
        function a:SetStartDelay(d) self.__startDelay = d end
        function a:GetStartDelay() return self.__startDelay or 0 end
        function a:SetEndDelay(d) self.__endDelay = d end
        function a:GetEndDelay() return self.__endDelay or 0 end
        function a:SetOrder(n) self.__order = n end
        function a:GetOrder() return self.__order or 1 end
        function a:SetSmoothing(s) self.__smoothing = s end
        function a:GetSmoothing() return self.__smoothing or "NONE" end
        function a:SetFromAlpha(v) self.__fromAlpha = v end
        function a:GetFromAlpha() return self.__fromAlpha or 0 end
        function a:SetToAlpha(v) self.__toAlpha = v end
        function a:GetToAlpha() return self.__toAlpha or 0 end
        function a:SetScaleFrom(x, y) self.__scaleFrom = { x, y } end
        function a:GetScaleFrom() local s = self.__scaleFrom or { 1, 1 } return s[1], s[2] end
        function a:SetScaleTo(x, y) self.__scaleTo = { x, y } end
        function a:GetScaleTo() local s = self.__scaleTo or { 1, 1 } return s[1], s[2] end
        if kind == "Translation" then
            function a:SetOffset(x, y) self.__offset = { x, y } end
            function a:GetOffset() local o = self.__offset or { 0, 0 } return o[1], o[2] end
        end
        return a
    end
    function g:GetAnimations() return unpack(self.__anims) end
    function g:SetAnimationSpeedMultiplier(k) self.__speed = k end
    function g:GetAnimationSpeedMultiplier() return self.__speed or 1 end
    -- OnPlay as it starts, OnStop when a playing group is stopped, as the
    -- client's AnimationGroup scripts. A looping group plays until stopped.
    function g:Play()
        self.__playing = true
        local fn = self.__scripts.OnPlay
        if fn then fn(self) end
    end
    function g:Stop()
        local was = self.__playing
        self.__playing = false
        local fn = self.__scripts.OnStop
        if was and fn then fn(self, true) end
    end
    function g:IsPlaying() return self.__playing == true end
    function g:SetLooping(kind) self.__looping = kind end
    function g:GetLooping() return self.__looping or "NONE" end
    return g
end
-- This client makes a TextureCoordTranslation only from an XML template: asked
-- for one from Lua it hands back a plain Animation with no SetOffset (seen in
-- game), so code calling SetOffset on it errors "attempt to call a nil value".
-- Made from a virtual AnimationGroup template in one of Daylight UI's own XML
-- files (the .xml lines of DaylightUI.toc), the group gets the template's
-- looping and its TextureCoordTranslation, aimed at the region it was made on.
local animTemplates
local function readAnimTemplates()
    animTemplates = {}
    for line in io.lines("DaylightUI.toc") do
        local file = line:gsub("\r", ""):gsub("\\", "/"):match("^([^#].-%.xml)%s*$")
        local fh = file and io.open(file)
        if fh then
            local xml = fh:read("*a")
            fh:close()
            for attrs, body in xml:gmatch("<AnimationGroup(.-)>(.-)</AnimationGroup>") do
                local name = attrs:match('name="([^"]+)"')
                if name then
                    local t = { looping = attrs:match('looping="([^"]+)"'), anims = {} }
                    for kind, a in body:gmatch("<(%w+)(.-)/>") do
                        t.anims[#t.anims + 1] = { kind = kind, duration = tonumber(a:match('duration="([^"]+)"')),
                            u = tonumber(a:match('offsetU="([^"]+)"')) or 0, v = tonumber(a:match('offsetV="([^"]+)"')) or 0 }
                    end
                    animTemplates[name] = t
                end
            end
        end
    end
end
do
    local makeGroup = Widget.CreateAnimationGroup
    function Widget:CreateAnimationGroup(name, template, ...)
        local g = makeGroup(self, name, template, ...)
        self.__animGroups = self.__animGroups or {}
        self.__animGroups[#self.__animGroups + 1] = g
        local make = g.CreateAnimation
        function g:CreateAnimation(kind, ...)
            if kind ~= "TextureCoordTranslation" then return make(self, kind, ...) end
            local a = make(self, "Animation", ...)
            local index = getmetatable(a).__index
            return setmetatable(a, { __index = function(t, k)
                if k == "SetOffset" or k == "GetOffset" then return nil end
                return index(t, k)
            end })
        end
        if type(template) == "string" then
            if not animTemplates then readAnimTemplates() end
            local t = animTemplates[template]
            if not t then error("unknown animation group template " .. template, 2) end
            if t.looping then g:SetLooping(t.looping) end
            for _, spec in ipairs(t.anims) do
                local a = make(g, spec.kind)
                a.__target, a.__offset = self, { spec.u, spec.v }
                if spec.duration then a:SetDuration(spec.duration) end
                function a:GetOffset() return self.__offset[1], self.__offset[2] end
                function a:GetTarget() return self.__target end
            end
        end
        return g
    end
    function Widget:GetAnimationGroups() return unpack(self.__animGroups or {}) end
    -- Tiling across: a texture repeated at its file's width instead of stretched.
    function Widget:SetHorizTile(on) self.__horizTile = on == true end
    function Widget:GetHorizTile() return self.__horizTile == true end
    function Widget:SetVertTile(on) self.__vertTile = on == true end
    function Widget:GetVertTile() return self.__vertTile == true end
end
-- As the client's Button:Click: PreClick, OnClick, PostClick, in order. A test's
-- click counts as the player's, so it is a hardware event while its scripts run.
function Widget:Click(button)
    button = button or "LeftButton"
    stub.hardware = (stub.hardware or 0) + 1
    for _, name in ipairs({ "PreClick", "OnClick", "PostClick" }) do
        local fn = self.__scripts[name]
        if fn then
            local ok, err = pcall(fn, self, button, false)
            if not ok then stub.hardware = stub.hardware - 1; error(err, 0) end
        end
    end
    stub.hardware = stub.hardware - 1
end

-- Runs fn inside a player key press or click (a slash command typed, a key
-- binding), the hardware event some calls need.
function stub.Key(fn, ...)
    stub.hardware = (stub.hardware or 0) + 1
    local ok, err = pcall(fn, ...)
    stub.hardware = stub.hardware - 1
    if not ok then error(err, 0) end
end

-- A call the client allows addon code only during a hardware event (a click or
-- key). Anywhere else (OnUpdate, an event, a timer) it's refused with
-- ADDON_ACTION_BLOCKED "UNKNOWN()" and doesn't run. Seen in game with
-- C_TradeSkillUI.OpenTradeSkill called from a timer. Returns true when the call may run.
function stub.HardwareOnly(what)
    if (stub.hardware or 0) > 0 or (stub.inSecure or 0) > 0 then return true end
    stub.errors[#stub.errors + 1] = "ADDON_ACTION_BLOCKED: " .. what .. " (no hardware event)"
    return false
end

-- A call only the game's own code may make: refused from addon code even inside a
-- click, with ADDON_ACTION_FORBIDDEN "UNKNOWN()" and the game's "blocked from an
-- action only available to the Blizzard UI" box. Seen in game with the guild's
-- Invite and Promote run from a click on an addon's menu. The game's secure slash
-- commands (/ginvite, /gpromote...) run inside a secure macro click are allowed.
-- Returns true when the call may run.
-- A call the client refuses from any macro, even a secure one with no addon
-- taint: the game's "A macro script has been blocked from an action only
-- available to the Blizzard UI" box. Seen in game with the guild's Invite run
-- by a secure /ginvite macro button. Returns true when the call may run.
function stub.NotFromMacro(what)
    if (stub.inMacro or 0) == 0 then return true end
    stub.errors[#stub.errors + 1] = "MACRO_ACTION_FORBIDDEN: " .. what
    return false
end

function stub.SecureOnly(what)
    if (stub.inSecure or 0) > 0 then return true end
    stub.errors[#stub.errors + 1] = "ADDON_ACTION_FORBIDDEN: " .. what
    return false
end
-- A button's font objects, one per state. Like the client, each change of
-- state (the mouse coming onto it or leaving, enabled or disabled) puts that
-- state's font object back on its label, the object's color with it. The game
-- menu's buttons carry GameFontHighlightLarge this way (MainMenuFrameTemplates.xml),
-- and their label grew back to it on mouse over (seen in game).
function Widget:SetNormalFontObject(f) self.__normalFont = f end
function Widget:GetNormalFontObject() return self.__normalFont end
function Widget:SetHighlightFontObject(f) self.__highlightFont = f end
function Widget:GetHighlightFontObject() return self.__highlightFont end
function Widget:SetDisabledFontObject(f) self.__disabledFont = f end
function Widget:GetDisabledFontObject() return self.__disabledFont end
local function stateFont(b, over)
    local obj
    if b.__disabled then obj = b.__disabledFont
    elseif over then obj = b.__highlightFont
    else obj = b.__normalFont end
    if type(obj) == "string" then obj = _G[obj] end
    local fs = type(obj) == "table" and type(b.GetFontString) == "function" and b:GetFontString()
    if type(fs) ~= "table" then return end
    fs:SetFontObject(obj)
    local c = obj.__textColor or { 1, 1, 1, 1 }
    fs.__textColor = { c[1], c[2], c[3], c[4] or 1 }
end
-- The mouse onto a button and off it: its state's font first, then its script.
-- The client runs a disabled button's OnEnter and OnLeave only after
-- SetMotionScriptsWhileDisabled(true) (SimpleButtonAPI).
local function motionOff(b) return b.__disabled == true and not b.__motionWhileDisabled end
function Widget:SetMotionScriptsWhileDisabled(on) self.__motionWhileDisabled = on and true or nil end
function Widget:GetMotionScriptsWhileDisabled() return self.__motionWhileDisabled == true end
function stub.MouseEnter(b)
    b.__over = true
    stateFont(b, true)
    if motionOff(b) then return end
    local fn = b.__scripts and b.__scripts.OnEnter
    if fn then fn(b) end
end
function stub.MouseLeave(b)
    b.__over = nil
    stateFont(b, false)
    if motionOff(b) then return end
    local fn = b.__scripts and b.__scripts.OnLeave
    if fn then fn(b) end
end
-- IsMouseOver() with no insets: true while stub.MouseEnter has the mouse on it.
function Widget:IsMouseOver() return self.__over == true end
-- True on the one frame that gets the mouse's OnEnter and OnLeave.
function Widget:IsMouseMotionFocus() return self.__over == true end
-- Buttons are enabled unless disabled, and run OnEnable/OnDisable on a change.
function Widget:IsEnabled() return self.__disabled ~= true end
function Widget:SetEnabled(on)
    local was = self:IsEnabled()
    self.__disabled = not on
    if was ~= (on and true or false) then stateFont(self, self.__over) end
    local fn = was ~= (on and true or false) and self.__scripts and self.__scripts[on and "OnEnable" or "OnDisable"]
    if fn then fn(self) end
end
function Widget:Enable() self:SetEnabled(true) end
function Widget:Disable() self:SetEnabled(false) end
-- "NORMAL" or "PUSHED", as the game's buttons report it.
function Widget:SetButtonState(s) self.__state = s end
function Widget:GetButtonState() return self.__state or "NORMAL" end
-- Only these have GetText in the client (SimpleButton, SimpleEditBox and
-- SimpleFontString API docs). Addon code asking any other widget fails as in
-- game; tests may still look.
local HAS_TEXT = { Button = true, CheckButton = true, EditBox = true, FontString = true }
function Widget:GetText()
    if not HAS_TEXT[self.__type] and fromAddon(2) then error("attempt to call a nil value (method 'GetText')", 2) end
    if self.__secretAspect and not isSecret(self.__text) then return stub.Secret(self.__text) end
    return self.__text
end
function Widget:HasAnySecretAspect() return self.__secretAspect == true end
-- Back to a fresh widget: the secret aspect, the text, the font, its anchors
-- and its alpha go ("Reset all script accessible values to their default
-- values", SimpleFrameScriptObjectAPIDocumentation). A text placed once and
-- then reset drew nothing in game until it was anchored again.
function Widget:SetToDefaults()
    self.__secretAspect, self.__secretAnchoring = nil, nil
    self.__text, self.__plainText = nil, nil
    if rawget(self, "__type") == "FontString" then self.__font = nil end
    self.__points = {}
    self.__alpha, self.__vertexAlpha, self.__secretAlpha = 1, nil, nil
end
function Widget:GetNumLetters()
    local t = self.__text
    if type(t) ~= "string" then return 0 end
    local _, n = string.gsub(t, "[^\128-\191]", "")
    return n
end
-- An edit box takes one line unless made multi-line. Enter in a one-line box
-- adds no line break and only fires OnEnterPressed, as in game.
function Widget:SetMultiLine(on) self.__multiLine = on and true or false end
function Widget:IsMultiLine() return self.__multiLine == true end
-- An edit box's room around its text (the chat box keeps its "Say:" label there).
function Widget:SetTextInsets(l, r, t, b) self.__insets = { l or 0, r or 0, t or 0, b or 0 } end
function Widget:GetTextInsets()
    local i = self.__insets
    if not i then return 0, 0, 0, 0 end
    return i[1], i[2], i[3], i[4]
end
function Widget:SetJustifyH(j) self.__justifyH = j end
function Widget:GetJustifyH() return self.__justifyH or "CENTER" end
-- The room between a wrapped text's lines (FontString:SetSpacing; the docs
-- say it refuses a secret).
function Widget:SetSpacing(v)
    if isSecret(v) then error("SetSpacing: secret argument") end
    self.__spacing = v
end
function Widget:GetSpacing() return self.__spacing or 0 end
function Widget:SetWordWrap(on) self.__wordWrap = on and true or false end
function Widget:CanWordWrap() return self.__wordWrap ~= false end
function Widget:SetMaxLines(n) self.__maxLines = n end
function Widget:GetMaxLines() return self.__maxLines or 0 end
function Widget:SetFormattedText(fmt, ...)
    local args = { ... }
    for i = 1, select("#", ...) do args[i] = stub.Plain(args[i]) end
    self.__plainText = string.format(stub.Plain(fmt), unpack(args, 1, select("#", ...)))
    if isSecret(fmt) then self.__text = stub.Secret(self.__plainText); self.__secretAnchoring = true; return end
    for i = 1, select("#", ...) do
        if isSecret((select(i, ...))) then
            self.__text = { secretFormat = fmt }; self.__secretAnchoring = true; return
        end
    end
    self.__text = string.format(fmt, ...)
    self.__secretAnchoring = nil
end
-- A SimpleHTML takes a tag first ("P", "H1"...) and keeps a color per tag.
function Widget:SetTextColor(r, g, b, a, x)
    if type(r) == "string" then
        self.__tagColor = self.__tagColor or {}
        self.__tagColor[r] = { g, b, a, x }
        return
    end
    self.__textColor = { r, g, b, a }
    -- A font string has one alpha too: SetTextColor's 4th value and SetAlpha
    -- write the same number, the later call winning (seen in game: macro names
    -- set to alpha 0, then given their color at alpha 1, showed). Under stub.AlphaRule.
    if stub.AlphaRule and rawget(self, "__type") == "FontString" and type(a) ~= "nil" then
        self.__vertexAlpha = a
    end
end
-- A check button keeps its checked state (SetChecked fires no script).
function Widget:SetChecked(on) self.__checked = on == true end
function Widget:GetChecked() return self.__checked == true end
-- A text showing a secret reads its color back as secret too. Seen in game on a
-- spell tooltip during the global cooldown.
function Widget:GetTextColor()
    local c = self.__textColor or { 1, 1, 1, 1 }
    local r, g, b, a = c[1], c[2], c[3], c[4] or 1
    -- The one alpha reads back here too, as a texture's vertex color does: a line
    -- hidden with SetAlpha(0) hands its color out clear (SimpleFontStringAPI:
    -- GetTextColor is secret for the Alpha aspect as well). Under stub.AlphaRule.
    if stub.AlphaRule and rawget(self, "__type") == "FontString" then
        a = self.__vertexAlpha
        if a == nil then a = self.__alpha or c[4] or 1 end
    end
    if isSecret(self.__text) then return stub.Secret(r), stub.Secret(g), stub.Secret(b), stub.Secret(a) end
    return r, g, b, a
end
function Widget:SetShadowOffset(x, y) self.__shadowOffset = { x, y } end
function Widget:SetShadowColor(r, g, b, a) self.__shadowColor = { r, g, b, a } end
-- StatusBar
-- A file goes on the fill texture, as in game (a texture object becomes the fill).
function Widget:SetStatusBarTexture(p)
    self.__barTexture = p
    if type(p) == "string" or type(p) == "number" then self:GetStatusBarTexture().__texture = p end
end
function Widget:GetStatusBarTexture()
    self.__fill = self.__fill or new("Texture", nil, self)
    return self.__fill
end
function Widget:SetSnapToPixelGrid(on) self.__snap = on and true or false end
function Widget:SetMinMaxValues(lo, hi) self.__min, self.__max = lo, hi end
-- The fill texture is sized by the value, so a secret value gives it secret
-- anchoring: its width and height read back secret, as seen in game.
function Widget:SetValue(v, interp)
    self.__value = v; self.__interp = interp
    if self.__type == "StatusBar" then self:GetStatusBarTexture().__heldSecret = isSecret(v) or nil end
end
function Widget:GetMinMaxValues() return self.__min, self.__max end
function Widget:GetValue() return self.__value end
function Widget:SetStatusBarColor(r, g, b, a) self.__barColor = { r, g, b, a } end
function Widget:GetStatusBarColor()
    local c = self.__barColor or { 1, 1, 1, 1 }
    return c[1], c[2], c[3], c[4]
end
-- Buttons take the mouse from the start, other frames once asked. On a protected
-- frame this is a protected change.
function Widget:EnableMouse(on)
    guard(self, "EnableMouse")
    self.__mouse = on and true or false
    self.__clicks, self.__motion = self.__mouse, self.__mouse
end

-- Clicks and hover can also be set apart. EnableMouse sets both.
function Widget:SetMouseClickEnabled(on)
    guard(self, "SetMouseClickEnabled")
    self.__clicks = on and true or false
end
function Widget:SetMouseMotionEnabled(on)
    guard(self, "SetMouseMotionEnabled")
    self.__motion = on and true or false
end
function Widget:IsMouseClickEnabled()
    if self.__clicks ~= nil then return self.__clicks end
    return self:IsMouseEnabled()
end
function Widget:IsMouseMotionEnabled()
    if self.__motion ~= nil then return self.__motion end
    return self:IsMouseEnabled()
end
-- Whether a key a frame gets also goes on to the game is restricted in a fight
-- (HasRestrictions in the frame API docs), so addon code can't change it in combat.
function Widget:EnableKeyboard(on) guard(self, "EnableKeyboard"); self.__keyboard = on and true or false end
function Widget:IsKeyboardEnabled() return self.__keyboard == true end
function Widget:SetPropagateKeyboardInput(on)
    if stub.combat and (stub.inSecure or 0) == 0 then
        error("ADDON_ACTION_BLOCKED: SetPropagateKeyboardInput in combat", 2)
    end
    self.__propagate = on and true or false
end
function Widget:GetPropagateKeyboardInput() return self.__propagate == true end
function Widget:IsMouseEnabled()
    if self.__mouse ~= nil then return self.__mouse end
    return self.__type == "Button" or self.__type == "CheckButton"
end
function Widget:EnableMouseWheel(on) self.__wheel = on and true or false end
function Widget:IsMouseWheelEnabled() return self.__wheel == true end
function Widget:SetHyperlinksEnabled(on) self.__links = on and true or false end
function Widget:GetHyperlinksEnabled() return self.__links == true end
-- ScrollFrame
function Widget:SetVerticalScroll(v) self.__vScroll = v end
function Widget:GetVerticalScroll() return self.__vScroll or 0 end
function Widget:SetScrollChild(c) self.__scrollChild = c; adopt(c, self); c.__parent = self end
function Widget:GetScrollChild() return self.__scrollChild end
function Widget:SetTimerDuration(d, interp, dir) self.__timer = { d, interp, dir } end
function Widget:SetReverseFill(v) self.__reverse = v end
function Widget:GetReverseFill() return self.__reverse end
-- A Cooldown's sweep: whether it's drawn and which way. The game defaults to
-- drawn, not reversed.
function Widget:SetDrawSwipe(v) self.__drawSwipe = v == true end
-- A Cooldown's own countdown numbers and the text they are drawn in.
function Widget:SetHideCountdownNumbers(v) self.__hideNumbers = v == true end
function Widget:GetCountdownFontString()
    self.__countdownText = self.__countdownText or self:CreateFontString(nil, "OVERLAY")
    return self.__countdownText
end
function Widget:GetDrawSwipe() if self.__drawSwipe == nil then return true end return self.__drawSwipe end
function Widget:SetSwipeColor(r, g, b, a) self.__swipeColor = { r, g, b, a } end
function Widget:SetReverse(v) self.__cdReverse = v == true end
function Widget:GetReverse() return self.__cdReverse == true end
function Widget:SetClipsChildren(v) self.__clips = v == true end
function Widget:DoesClipChildren() return self.__clips == true end
-- The level a frame is drawn at. The client draws everything inside a clipping frame at
-- that frame's own level, whatever levels the pieces inside have (seen in game on the
-- options window's scroll frame and on retail's talking head).
function stub.DrawnLevel(f)
    local level, p = f:GetFrameLevel(), f:GetParent()
    while p do
        if p.DoesClipChildren and p:DoesClipChildren() then level = p:GetFrameLevel() end
        p = p:GetParent()
    end
    return level
end
function Widget:SetOrientation(v) self.__orientation = v end
function Widget:GetOrientation() return self.__orientation or "HORIZONTAL" end
-- Masks
function Widget:CreateMaskTexture() return new("MaskTexture", nil, self) end
function Widget:AddMaskTexture(m)
    self.__masks = self.__masks or {}
    if #self.__masks >= 3 then error("Texture already has the maximum number of mask textures (3)") end
    self.__masks[#self.__masks + 1] = m
end
function Widget:GetNumMaskTextures() return #(self.__masks or {}) end
function Widget:GetMaskTexture(i) return (self.__masks or {})[i] end
function Widget:RemoveMaskTexture(m)
    for i, x in ipairs(self.__masks or {}) do
        if x == m then table.remove(self.__masks, i) return end
    end
end
-- The client takes a file path or id (textureAsset: cstring?), secret or not,
-- and errors on anything else, a function or a table.
function Widget:SetTexture(p, wrapH, wrapV, filter)
    local kind = type(p)
    if p ~= nil and kind ~= "string" and kind ~= "number" and not isSecret(p) then
        error("bad argument #1 to 'SetTexture' (string expected, got " .. kind .. ")", 2)
    end
    -- The docs say it takes secrets, but the client refuses a secret file name
    -- (seen in game, a battleground player's hidden class joined into a path).
    -- A secret file id (a cast's icon) is fine.
    if isSecret(p) and type(rawget(p, "__value")) == "string" then error("Texture:SetTexture(): Cannot set texture to a secret string value.", 2) end
    self.__texture = p; self.__wrap = wrapH; self.__filter = filter; self.__atlas = nil; return true
end
function Widget:GetTexture() return self.__texture end
-- The client knows a file by its id, so a texture set by path reads back the id
-- when the file has one. Tests list them in stub.fileIDs (lowercase, backslashes,
-- no extension).
stub.fileIDs = {}
function Widget:GetTextureFileID()
    local t = self.__texture
    if type(t) == "number" then return t end
    if type(t) ~= "string" then return nil end
    return stub.fileIDs[(t:lower():gsub("/", "\\"):gsub("%.%w+$", ""))]
end
-- The client refuses secret times in SetCooldown from tainted code (ActionButton.lua),
-- and any code on an addon frame is tainted. Frames the game owns (__game) aren't checked.
function Widget:Pause() self.__paused = true end   -- a cooldown stops where it is
function Widget:SetCooldown(start, duration, modRate)
    if isSecret(start) or isSecret(duration) or isSecret(modRate) then
        local owner = self.__parent
        if not (owner and owner.__game) then
            stub.secretCooldownErrors = (stub.secretCooldownErrors or 0) + 1
            error("bad argument #1 to 'SetCooldown' (Usage: self:SetCooldown(start, duration [, modRate]). "
                .. "Secret values are only allowed during untainted execution for this argument.)", 2)
        end
    end
    self.__cooldown = { start, duration, modRate }
end
-- A Cooldown fed a duration object, which the client then runs by itself.
function Widget:SetCooldownFromDurationObject(d, clearIfZero) self.__duration = d end
-- A Cooldown cleared: no time left on it, as in the client.
function Widget:Clear() self.__cooldown, self.__duration = nil, nil end
function Widget:GetDebugName() return self.__name or ("<" .. tostring(self.__type) .. ">") end
-- stub.measure(fs) returns width, height from real font metrics when a tool sets
-- it (tools/snap.lua for screenshots). Tests use 7 px per letter and no height.
-- A text showing a secret has secret anchoring, and its width comes back
-- secret ("SecretWhenAnchoringSecret"), as the client's.
-- Text can't be drawn smaller than a few pixels, so under a tiny scale (the
-- window kit's aside holder, 0.001) a text measures far wider in its frame's
-- own units than it does on screen. Seen in game: the profession window's
-- Create All button, sized to its text while held aside, came back wider than
-- the screen. The exact floor is a guess; stub.TEXT_MIN_SCALE models it.
stub.TEXT_MIN_SCALE = 0.05
local function tinyScale(w, self)
    local e = type(self.GetEffectiveScale) == "function" and self:GetEffectiveScale()
    if type(e) == "number" and e > 0 and e < stub.TEXT_MIN_SCALE then return w * stub.TEXT_MIN_SCALE / e end
    return w
end
function Widget:GetStringWidth()
    if isSecret(self.__text) or self.__secretAspect or rawget(self, "__heldSecret")
        or rawget(self, "__anchoredSecret") then return stub.Secret(56) end
    if type(self.__text) ~= "string" then return 0 end
    if stub.measure then return (stub.measure(self)) end
    -- Color codes take no room; an inline icon (|T...|t, |A...|a) is one
    -- square about the text's height, as the client draws it.
    local shown = self.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "ii"):gsub("|A.-|a", "ii")
    return tinyScale(#shown * 7, self)
end
-- A button's label, measured like a text.
function Widget:GetTextWidth() return self:GetStringWidth() end
function Widget:GetUnboundedStringWidth()
    if stub.measure and type(self.__text) == "string" then return (stub.measure(self, true)) end
end
-- A stub.measure that wraps like the client: word by word at the text's set
-- width, each letter drawn to whole pixels at the text's effective scale, so
-- the same text at the same width can wrap a line sooner at another scale.
-- letterW: a letter's width at scale 1 (default 7); lineH: a line's height.
function stub.PixelMeasure(letterW, lineH)
    letterW, lineH = letterW or 7, lineH or 14
    return function(fs, unbounded)
        local text = (fs.__text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local e = type(fs.GetEffectiveScale) == "function" and fs:GetEffectiveScale() or 1
        if type(e) ~= "number" or e <= 0 then e = 1 end
        local per = math.max(1, math.floor(letterW * e + 0.5)) / e
        local set = fs:GetWidth() or 0
        if unbounded or set <= 0 or text == "" then return #text * per, lineH end
        local lines, used, widest = 1, 0, 0
        for word in text:gmatch("%S+") do
            local w = #word * per
            if used > 0 and used + per + w > set + 0.001 then
                lines, used = lines + 1, w
            else
                used = used > 0 and used + per + w or w
            end
            if used > widest then widest = used end
        end
        return math.min(widest, set), lines * lineH
    end
end

-- Like the client, a text held to a height measures only the lines that fit in
-- it (the rest is cut with "..."); a height of 0 lets it grow again.
function Widget:GetStringHeight()
    if stub.measure and type(self.__text) == "string" then
        local h = select(2, stub.measure(self))
        local cap = self.__h
        if type(h) == "number" and type(cap) == "number" and cap > 0 and h > cap then return cap end
        return h
    end
end

-- The client's custom aura container. It records groups and, like the game
-- (Blizzard_CustomAuraContainer.lua AddAuraGroup, CreateFrameBatch), builds a
-- batch of AURA_BATCH buttons the moment a group is added and runs initializeFrame
-- on each. The group's first button is g.button. The batch size matches
-- CustomAuraContainerConstants.FrameCreationBatchSize as counted in game.
stub.AURA_BATCH = 10
local newAuraButton
local function newAuraContainer(name, parent, template)
    if stub.noAuraContainer then error("Unknown frame type 'AuraContainer'") end
    local c = new("AuraContainer", name, parent, template)
    c.__groups, c.__groupOrder = {}, {}
    -- As the game's AuraContainerSharedMixin:SetUnit: a new unit re-reads every
    -- aura by itself, the same unit does nothing.
    function c:SetUnit(u)
        assert(type(u) == "string")
        if self.__unit ~= u then
            self.__unit = u
            self:UpdateAllAuras()
        end
    end
    function c:GetUnit() return self.__unit end
    function c:UpdateAllAuras() self.__refreshes = (self.__refreshes or 0) + 1 end
    -- The game's checks on a group's candidate filters (ValidateCandidateFilters,
    -- Blizzard_CustomAuraContainer.lua): nil or a table, its spell and type lists
    -- tables, maxDuration a number of 0 or more, the flags booleans.
    local function validCandidates(cand)
        assert(cand == nil or type(cand) == "table", "candidateFilters must be a table or nil.")
        if cand == nil then return end
        for _, f in ipairs({ "includeSpellIDs", "excludeSpellIDs", "includeDispelTypes", "excludeDispelTypes" }) do
            assert(cand[f] == nil or type(cand[f]) == "table", f .. " must be a table or nil")
        end
        assert(cand.maxDuration == nil or (type(cand.maxDuration) == "number" and cand.maxDuration >= 0),
            "maxDuration must be a non-negative number or nil.")
        for _, f in ipairs({ "isFromPlayerOrPlayerPet", "isRoleAura", "isPriorityAura", "isStealable", "nameplateShowAll",
                             "nameplateShowPersonal", "canApplyAura", "isBossAura", "isBossOrRoleAura" }) do
            assert(cand[f] == nil or type(cand[f]) == "boolean", f .. " must be a boolean or nil.")
        end
    end
    -- The game's ValidateSortOptions: both must be values of their enums.
    local function validSort(method, dir)
        local okMethod, okDir = false, false
        for _, v in pairs(AuraContainerSortMethod) do if v == method then okMethod = true end end
        for _, v in pairs(AuraContainerSortDirection) do if v == dir then okDir = true end end
        assert(okMethod, "sortMethod must be a valid AuraContainerSortMethod.")
        assert(okDir, "sortDirection must be a valid AuraContainerSortDirection.")
    end
    function c:AddAuraGroup(key, filter, opts)
        if stub.refuseAuraFilters and stub.refuseAuraFilters[filter] then error("Invalid aura filter: " .. filter) end
        assert(not self.__groups[key], "duplicate group " .. key)
        validCandidates(opts and opts.candidateFilters)
        -- Left out, the game's defaults fill in (CustomAuraContainerGroupDefaultOptions).
        local method, dir = opts and opts.sortMethod or 0, opts and opts.sortDirection or 0
        validSort(method, dir)
        local g = { filter = filter, opts = opts, max = opts and opts.maxFrameCount, layout = opts and opts.layout,
                    sort = { method, dir } }
        self.__groups[key] = g
        self.__groupOrder[#self.__groupOrder + 1] = key
        self.__untrusted = true
        if opts and opts.initializeFrame then
            g.buttons = {}
            for i = 1, stub.AURA_BATCH do g.buttons[i] = newAuraButton(self, opts.initializeFrame) end
            g.button = g.buttons[1]
        end
    end
    -- Weapon enchants drawn by the container itself (Blizzard_AuraContainerEnchantments.lua).
    -- A slot is added once (a second add asserts), switched on and off, never
    -- removed. The client fills it from C_PaperDollInfo.GetTemporaryEnchantmentInfo,
    -- in combat too.
    c.__enchants = {}
    local function validSlot(slot)
        assert(slot == 0 or slot == 1 or slot == 2, "itemEnchantmentSlot must be a valid AuraContainerItemEnchantmentSlot.")
    end
    function c:AddItemEnchantment(slot, opts)
        validSlot(slot)
        assert(not self.__enchants[slot], "item enchantment already exists with this slot.")
        assert(opts == nil or opts.hidePermanent == nil or type(opts.hidePermanent) == "boolean", "hidePermanent must be a boolean or nil.")
        local e = { opts = opts, enabled = true }
        self.__enchants[slot] = e
        self.__untrusted = true
        if opts and opts.initializeFrame then e.button = newAuraButton(self, opts.initializeFrame) end
        return e.button
    end
    function c:SetItemEnchantmentEnabled(slot, on)
        validSlot(slot)
        assert(type(on) == "boolean", "enabled must be a boolean.")
        assert(self.__enchants[slot], "item enchantment was not found with this slot.")
        self.__enchants[slot].enabled = on
    end
    function c:SetItemEnchantmentLayout(l)
        assert(l == nil or l.placement == nil or l.placement == 0 or l.placement == 1, "placement must be a valid CustomAuraContainerItemEnchantmentPlacement.")
        self.__enchantLayout = l
    end
    function c:SetItemEnchantmentSortMethod(method, dir)
        assert(method == 0 or method == 1, "sortMethod must be a valid AuraContainerItemEnchantmentSortMethod.")
        assert(dir == 0 or dir == 1, "sortDirection must be a valid AuraContainerSortDirection.")
        self.__enchantSort = { method, dir }
    end
    function c:SetAuraGroupMaxFrameCount(key, n) assert(self.__groups[key], key); self.__groups[key].max = n end
    -- Changes a group's candidate filters in place (SetAuraGroupCandidateFilters):
    -- the group re-reads its auras at once, and nil clears them.
    function c:SetAuraGroupCandidateFilters(key, cand)
        assert(self.__groups[key], "aura group was not found with this key.")
        validCandidates(cand)
        local g = self.__groups[key]
        g.opts = g.opts or {}
        g.opts.candidateFilters = cand
        self.__candidateSets = (self.__candidateSets or 0) + 1
        self.__refreshes = (self.__refreshes or 0) + 1
    end
    -- SetAuraGroupFilterString (Blizzard_CustomAuraContainer.lua): a new filter for a
    -- group already added; the same string again does nothing, a new one re-reads.
    function c:SetAuraGroupFilterString(key, filter)
        assert(self.__groups[key], "aura group was not found with this key.")
        assert(type(filter) == "string", "invalid filter string")
        if stub.refuseAuraFilters and stub.refuseAuraFilters[filter] then error("Invalid aura filter: " .. filter) end
        local g = self.__groups[key]
        if g.filter == filter then return end
        g.filter = filter
        self.__filterSets = (self.__filterSets or 0) + 1
        self.__refreshes = (self.__refreshes or 0) + 1
    end
    -- SetAuraGroupSortMethod: a new order for a group already added; the client
    -- re-sorts its buttons on the next refresh.
    function c:SetAuraGroupSortMethod(key, method, dir)
        assert(self.__groups[key], "aura group was not found with this key.")
        validSort(method, dir)
        self.__groups[key].sort = { method, dir }
        self.__sortSets = (self.__sortSets or 0) + 1
    end
    function c:SetAuraGroupLayout(key, l) assert(self.__groups[key], key); self.__groups[key].layout = l end
    -- One aura shown by itself (CustomAuraContainerSharedMixin:AddAuraSlot): a
    -- non-empty key used once, a filter string, the same display options as a
    -- group's; its one button is made (initializeFrame run) and handed back. The
    -- addon anchors it itself. Kept in c.__slots[key] = { filter, opts, button, enabled }.
    c.__slots = {}
    function c:AddAuraSlot(key, filter, opts)
        assert(type(key) == "string" and key ~= "", "slotKey must be a non-empty string.")
        assert(type(filter) == "string" and filter ~= "", "invalid filter string")
        assert(not self.__slots[key], string.format("aura slot '%s' already exists with this key.", key))
        validCandidates(opts and opts.candidateFilters)
        validSort(opts and opts.sortMethod or 0, opts and opts.sortDirection or 0)
        local slot = { filter = filter, opts = opts, enabled = true }
        self.__slots[key] = slot
        slot.button = newAuraButton(self, opts and opts.initializeFrame or function() end)
        return slot.button
    end
    local function slotOf(self, key)
        local slot = self.__slots[key]
        assert(slot, "aura slot was not found with this key.")
        return slot
    end
    function c:SetAuraSlotEnabled(key, enabled)
        assert(type(enabled) == "boolean", "enabled must be a boolean.")
        slotOf(self, key).enabled = enabled
    end
    function c:IsAuraSlotEnabled(key) return slotOf(self, key).enabled end
    function c:GetAuraSlotFrame(key) local slot = self.__slots[key]; return slot and slot.button or nil end
    function c:SetFlowLayoutAnchorPoint(p) self.__anchorPoint = p end
    function c:SetFlowLayoutGrowthDirection(h, v) self.__growth = { h, v } end
    function c:SetFlowLayoutMaximumLineSize(n) self.__lineSize = n end
    return c
end

-- The client giving a button its aura or taking it away, as in
-- CustomAuraButtonPrivateMixin:ApplyVisibility (Blizzard_CustomAuraButton.lua).
-- Shown for an aura, its shown animations play when it comes up and stop when it
-- has none. This is the client's own code, so it runs in fights and under
-- restrictions too.
function stub.AuraVisible(btn, on, applications)
    local was = btn.__auraShown == true
    btn.__auraShown = on and true or false
    -- The client's own SetShown is never refused, unlike an addon's on a locked
    -- button. OnShow/OnHide run on what's shown inside it.
    local wasShown = rawget(btn, "__shown")
    rawset(btn, "__shown", on and true or false)
    if (on and true or false) ~= (wasShown and true or false) and parentsShown(btn) then
        cascade(btn, on and "OnShow" or "OnHide")
    end
    for _, g in ipairs(btn.__shownAnims or {}) do
        if on and not was then g:Play() elseif not on then g:Stop() end
    end
    -- ApplyApplicationBar: the bar shows at its least applications OR MORE.
    local bar = btn.__appBar
    if bar then
        local want = on and (applications or 0) >= (btn.__appBarOpts.minApplications or 0)
        if (rawget(bar, "__shown") and true or false) ~= want then
            rawset(bar, "__shown", want)
            if parentsShown(bar) then cascade(bar, want and "OnShow" or "OnHide") end
        end
    end
end

-- The client handing a button an aura (on = true) or clearing it, as in
-- OnAuraInstanceAssigned / OnAuraInstanceCleared: the assigned animations stop and
-- play again for the new aura (ApplyAuraAssignmentAnimations), then ApplyVisibility.
-- One aura replacing another on a shown button plays no shown animation.
function stub.AuraAssign(btn, on)
    for _, g in ipairs(btn.__assignedAnims or {}) do g:Stop() end
    if on then
        for _, g in ipairs(btn.__assignedAnims or {}) do g:Play() end
    end
    stub.AuraVisible(btn, on)
end

-- A button the client makes for a group or a weapon slot. Its initializeFrame
-- runs once, then it's locked like the game's (see isLocked).
function newAuraButton(c, initializeFrame)
    local btn = new("Button", nil, c)
    -- Every piece handed to the button must be the right type and live inside it
    -- (AuraContainerUtil.ValidateInboundScriptObject), so a bar parented elsewhere errors.
    local function inbound(owner, obj, kind)
        if type(obj) ~= "table" or obj.__type ~= kind then
            error(string.format("bad object '%s' in function call (expected object type '%s', got '%s')",
                tostring(obj), kind, type(obj) == "table" and tostring(obj.__type) or type(obj)), 3)
        end
        local p = obj.__parent
        while p and p ~= owner do p = p.__parent end
        if p ~= owner then
            error(string.format("bad object '%s' in function call (must be the owner or a direct or indirect descendant of owner)",
                obj:GetDebugName()), 3)
        end
    end
    function btn:SetIcon(t) inbound(self, t, "Texture"); self.__icon = t end
    function btn:SetDurationCooldown(cd) inbound(self, cd, "Cooldown"); self.__cooldown = cd end
    -- The client writes the count into the text at once, so a text with no font
    -- yet is refused (seen in game) like any SetText.
    function btn:SetApplicationCount(fs)
        inbound(self, fs, "FontString")
        if stub.FontRule and not fs.__font then error("FontString:SetText(): Font not set", 2) end
        self.__count = fs
    end
    function btn:SetDurationText(fs, opts) inbound(self, fs, "FontString"); self.__time, self.__timeOpts = fs, opts end
    function btn:SetDurationBar(bar, opts) inbound(self, bar, "StatusBar"); self.__bar, self.__barOpts = bar, opts end
    -- Played by the client as the button comes up for a new aura. Kept in __shownAnims.
    function btn:AddAuraShownAnimation(g)
        inbound(self, g, "AnimationGroup")
        self.__shownAnims = self.__shownAnims or {}
        table.insert(self.__shownAnims, g)
    end
    function btn:RemoveAuraShownAnimation(g)
        for i, x in ipairs(self.__shownAnims or {}) do
            if x == g then table.remove(self.__shownAnims, i); return end
        end
    end
    function btn:ClearAuraShownAnimations() self.__shownAnims = {} end
    -- A bar the client fills with the stack count and shows from minApplications
    -- up (ApplyApplicationBar); it must be a StatusBar inside the button.
    function btn:SetApplicationBar(bar, opts)
        inbound(self, bar, "StatusBar")
        self.__appBar = bar
        self.__appBarOpts = { minApplications = opts and opts.minApplications or 0, maxApplications = opts and opts.maxApplications or 0 }
    end
    -- Played by the client each time the button is given an aura, also one aura
    -- replacing another on a button already shown. Kept in __assignedAnims.
    function btn:AddAuraAssignedAnimation(g)
        inbound(self, g, "AnimationGroup")
        self.__assignedAnims = self.__assignedAnims or {}
        table.insert(self.__assignedAnims, g)
    end
    -- Shown by the client only while the aura is close enough to its end to be
    -- refreshed without losing time. Any region inside the button, once each
    -- (Blizzard_CustomAuraButton.lua). Kept in __pandemic.
    function btn:AddPandemicRegion(r)
        if type(r) ~= "table" or not r.SetAlpha then error("bad object in function call (expected a Region)", 2) end
        inbound(self, r, r.__type)
        self.__pandemic = self.__pandemic or {}
        for _, x in ipairs(self.__pandemic) do
            if x == r then error("Display element has already been added.", 2) end
        end
        table.insert(self.__pandemic, r)
    end
    function btn:ClearPandemicRegions() self.__pandemic = {} end
    -- From AuraButtonSharedMixin (Blizzard_AuraButton.lua), part of the game's template.
    function btn:SetCancelAuraButtons(b) self.__cancelButtons = b end
    btn.__inAura = btn
    initializeFrame(btn)
    btn.__auraLock = true
    return btn
end

-- The combat text feed. GetCurrentEventInfo is SecretReturns; a test sets the
-- message with stub.CombatTextInfo = { data, arg3, arg4 }.
_G.C_CombatText = {
    SetActiveUnit = function(u) stub.combatTextUnit = u end,
    GetActiveUnit = function() return stub.combatTextUnit end,
    GetCurrentEventInfo = function()
        local info = stub.CombatTextInfo or { 12 }
        local function hide(v) if v ~= nil then return stub.Secret(v) end end
        return hide(info[1]), hide(info[2]), hide(info[3])
    end,
}

-- A ScrollingMessageFrame. The game's ScrollingMessageFrameMixin is Lua
-- (Blizzard_SharedXML/ScrollingMessageFrame.lua) and not in the API docs, so its
-- methods are copied here as the game has them. Messages are stored oldest first
-- (GetMessageInfo(1) is the oldest) and scrolled by line count. AddMessage while
-- scrolled up keeps the view, and ScrollToBottom/ScrollToTop reset the fade.
-- Lines fade after 120 s like ChatFrameMixin. f.lines: { text, r, g, b, timestamp }.
function stub.MessageFrame(f)
    f.lines, f.scrollOffset, f.maxLines = {}, 0, 120
    f.timeVisibleSecs, f.shouldFadeAfterInactivity, f.fadeResets = 120, true, 0
    f.onDisplayRefreshedCallbacks = {}
    -- The shown lines, newest at the bottom, as the mixin's RefreshDisplay builds
    -- them: each font string gets its message's text, color and entry, then the
    -- redraw callbacks run.
    f.visibleLines = {}
    -- The game draws its lines in a child that clips (ScrollingMessageFrame.xml),
    -- and lays out one row more than fits (CalculateNumVisibleLines: ceil + 1), so
    -- the top row sits past the frame's top, cut off by that clip.
    f.FontStringContainer = new("Frame", nil, f)
    f.FontStringContainer:SetAllPoints(f)
    f.FontStringContainer:SetClipsChildren(true)
    function f:FakeRefresh()
        local size = (self.font and self.font[2]) or 14
        local n, shown = #self.lines, 0
        local room = math.ceil(((self:GetHeight() or 0) > 0 and self:GetHeight() or 200) / (size + 3)) + 1
        self.fakeRows = room
        for i = 1, room do
            local l = self.lines[n - self.scrollOffset - i + 1]
            local fs = self.visibleLines[i]
            if l then
                if not fs then
                    fs = self.FontStringContainer:CreateFontString()
                    self.visibleLines[i] = fs
                end
                fs:SetFont(self.font and self.font[1] or "GameFont", size, self.font and self.font[3] or "")
                fs:ClearAllPoints()
                fs:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 0, (i - 1) * (size + 3))
                fs:SetPoint("RIGHT", self, "RIGHT")
                fs:SetJustifyH("LEFT")
                fs:SetWordWrap(false)
                fs:SetText(l[1])
                fs:SetTextColor(l[2] or 1, l[3] or 1, l[4] or 1)
                fs.messageInfo = { message = l[1], timestamp = l.timestamp, extraData = l.extra }
                fs:SetAlpha(1)
                fs:Show()
                shown = i
            elseif fs then
                fs:Hide()
                fs.messageInfo = nil
            end
        end
        for i = room + 1, #self.visibleLines do self.visibleLines[i]:Hide() end
        for _, fn in ipairs(self.onDisplayRefreshedCallbacks) do fn(self) end
        return shown
    end
    function f:AddMessage(msg, r, g, b, ...)
        local n = select("#", ...)
        local extra = n > 0 and { ... } or nil
        if extra then extra.n = n end
        table.insert(self.lines, { msg, r, g, b, timestamp = GetTime(), extra = extra })
        while #self.lines > self.maxLines do table.remove(self.lines, 1) end
        if self.scrollOffset ~= 0 then self:ScrollUp() end
    end
    -- The mixin's BackFillMessage: an older line goes in at the top, the view
    -- stays where it is. That a full frame takes no more is a guess (its
    -- CircularBuffer's PushBack wasn't read).
    function f:BackFillMessage(msg, r, g, b, ...)
        if #self.lines >= self.maxLines then return end
        local n = select("#", ...)
        local extra = n > 0 and { ... } or nil
        if extra then extra.n = n end
        table.insert(self.lines, 1, { msg, r, g, b, timestamp = GetTime(), extra = extra })
    end
    -- The predicate gets each entry unpacked like the mixin's UnpackageEntry:
    -- message, r, g, b, then whatever else AddMessage was given.
    function f:RemoveMessagesByPredicate(pred)
        local keep = {}
        for _, l in ipairs(self.lines) do
            local x = l.extra
            local gone
            if x then gone = pred(l[1], l[2], l[3], l[4], unpack(x, 1, x.n)) else gone = pred(l[1], l[2], l[3], l[4]) end
            if not gone then keep[#keep + 1] = l end
        end
        self.lines = keep
    end
    function f:GetNumMessages() return #self.lines end
    -- Like the mixin's UnpackageEntry: message, r, g, b, then what AddMessage got after them.
    function f:GetMessageInfo(i)
        local l = self.lines[i]
        if not l then return end
        local x = l.extra
        if x then return l[1], l[2], l[3], l[4], unpack(x, 1, x.n) end
        return l[1], l[2], l[3], l[4]
    end
    -- The mixin's TransformMessages: each entry the predicate picks is replaced by
    -- what transformFunction returns for it, packaged again with a new timestamp.
    function f:TransformMessages(pred, fn)
        for i, l in ipairs(self.lines) do
            local x = l.extra
            local function args() if x then return l[1], l[2], l[3], l[4], unpack(x, 1, x.n) end return l[1], l[2], l[3], l[4] end
            if pred(args()) then
                local out = (function(...) return { n = select("#", ...), ... } end)(fn(args()))
                local n = out.n
                local extra = n > 4 and { unpack(out, 5, n) } or nil
                if extra then extra.n = n - 4 end
                self.lines[i] = { out[1], out[2], out[3], out[4], timestamp = GetTime(), extra = extra }
            end
        end
    end
    function f:Clear() self.lines = {}; self.scrollOffset = 0 end
    function f:GetMaxScrollRange() return math.max(#self.lines - 1, 0) end
    function f:SetScrollOffset(o)
        o = math.max(0, math.min(o, self:GetMaxScrollRange()))
        if o == self.scrollOffset then return end
        self.scrollOffset = o
        if self.onScrollChangedCallback then self.onScrollChangedCallback(self, o) end
    end
    function f:SetOnScrollChangedCallback(fn) self.onScrollChangedCallback = fn end
    -- Like CalculateNumVisibleLines, with one fixed line spacing.
    function f:GetNumVisibleLines() return math.ceil((self:GetHeight() or 0) / 14) + 1 end
    function f:GetScrollOffset() return self.scrollOffset end
    function f:ScrollByAmount(n) self:SetScrollOffset(self.scrollOffset + n) end
    function f:ScrollUp() self:ScrollByAmount(1) end
    function f:ScrollDown() self:ScrollByAmount(-1) end
    function f:PageUp() self:ScrollByAmount(5) end
    function f:PageDown() self:ScrollByAmount(-5) end
    function f:ScrollToTop() self:SetScrollOffset(self:GetMaxScrollRange()); self:ResetAllFadeTimes() end
    function f:ScrollToBottom() self:SetScrollOffset(0); self:ResetAllFadeTimes() end
    function f:AtTop() return self.scrollOffset == self:GetMaxScrollRange() end
    function f:AtBottom() return self.scrollOffset == 0 end
    function f:SetMaxLines(n) self.maxLines = n end
    function f:GetMaxLines() return self.maxLines end
    function f:SetFading(on) self.shouldFadeAfterInactivity = not not on end
    function f:GetFading() return self.shouldFadeAfterInactivity end
    function f:SetTimeVisible(t) self.timeVisibleSecs = t end
    function f:GetTimeVisible() return self.timeVisibleSecs end
    function f:SetFadeDuration(t) self.fadeDurationSecs = t end
    function f:GetFadeDuration() return self.fadeDurationSecs end
    function f:ResetAllFadeTimes() self.fadeResets = self.fadeResets + 1 end
    function f:SetInsertMode(m) self.insertMode = m end
    function f:SetTextCopyable(on) self.textIsCopyable = not not on end
    function f:IsTextCopyable() return self.textIsCopyable == true end
    function f:SetIndentedWordWrap(on) self.indentedWordWrap = on end
    function f:SetFont(file, size, flags) self.font = { file, size, flags } end
    function f:GetFont() local t = self.font or {}; return t[1], t[2], t[3] end
    function f:SetJustifyH(j) self.justifyH = j end
    function f:GetJustifyH() return self.justifyH or "LEFT" end
    function f:SetShadowOffset(x, y) self.shadowOffset = { x, y } end
    function f:SetShadowColor(...) self.shadowColor = { ... } end
    function f:AddOnDisplayRefreshedCallback(fn) table.insert(self.onDisplayRefreshedCallbacks, fn) end
    return f
end

-- The client's CreateFont(name) returns a Font object (font, size, color, justify,
-- shadow), global by its name. It has no frame, so it never shows up in EnumerateFrames.
_G.CreateFont = function(name)
    local f = setmetatable({ __type = "Font", __name = name, __shown = true, __events = {}, __unitEvents = {},
        __scripts = {}, __attrs = {}, __points = {}, __scale = 1, __level = 0 }, WidgetMT)
    if name then _G[name] = f end
    return f
end

_G.CreateFrame = function(objType, name, parent, template)
    if objType == "AuraContainer" then return newAuraContainer(name, parent, template) end
    if objType == "ScrollingMessageFrame" then return stub.MessageFrame(new("Frame", name, parent, template)) end
    local f = new(objType, name, parent, template)
    if template and string.find(template, "Secure", 1, true) then f.__protected = true end
    if template then
        for t in string.gmatch(template, "[^,%s]+") do
            local build = stub.TEMPLATES[t]
            if build then build(f) end
        end
    end
    return f
end

-- ---------------------------------------------------------------------
-- Events, scripts, timers
-- ---------------------------------------------------------------------

-- Payload secrets (tests/secret_api.lua, from the game's event docs). While an
-- event's condition holds, addon handlers get its payload as secrets, e.g.
-- UNIT_AURA's unit and updateInfo while auras are restricted, or CHAT_MSG_* in
-- chat lockdown. The client still filters RegisterUnitEvent by the real unit.
-- Handlers written in tests/ (the game's own code, test frames) get the plain
-- payload, since untainted code may use secrets.
local addonHandler = setmetatable({}, { __mode = "k" })
local function isAddonHandler(fn)
    local v = addonHandler[fn]
    if v == nil then
        local info = debug.getinfo(fn, "S")
        local src = info and info.source or ""
        v = string.sub(src, 1, 1) == "@" and not string.find(src, "^@%.?/?tests[/\\]")
        addonHandler[fn] = v
    end
    return v
end
stub.IsAddonHandler = isAddonHandler

-- When the game's code shows, hides, resizes or enables a frame, the scripts
-- of the pieces inside it run inside that call, before the frame's own
-- OnShow (seen in game: a confirm box's buttons and their size changes ran
-- before its OnShow, where the controller code stores the box's actions). An
-- addon's script there leaves the rest of the game's call tainted. Lists each
-- "piece.script" under frame (not frame itself) where addon code would run.
-- scripts narrows it to a list, for a window whose pieces only the game's
-- showing and enabling reach (a mouse press there starts with the player).
stub.INSIDE_SCRIPTS = { "OnShow", "OnHide", "OnSizeChanged", "OnEnable", "OnDisable",
    "OnMouseDown", "OnMouseUp", "OnEditFocusGained", "OnEditFocusLost", "OnTextChanged" }
function stub.AddonScriptsInside(frame, scripts)
    local found = {}
    local function handlers(f, fn, out)
        local parts = rawget(f, "__hookParts")
        local pair = parts and parts[fn]
        if pair then
            if pair[1] then handlers(f, pair[1], out) end
            handlers(f, pair[2], out)
        elseif fn then
            out[#out + 1] = fn
        end
        return out
    end
    local function walk(f, path)
        for i, child in ipairs({ f:GetChildren() }) do
            local name = path .. "." .. (child:GetName() or tostring(i))
            for _, script in ipairs(scripts or stub.INSIDE_SCRIPTS) do
                for _, fn in ipairs(handlers(child, child:GetScript(script), {})) do
                    if isAddonHandler(fn) then
                        local info = debug.getinfo(fn, "S")
                        found[#found + 1] = name .. "." .. script .. " (" .. info.short_src .. ":" .. info.linedefined .. ")"
                    end
                end
            end
            walk(child, name)
        end
    end
    walk(frame, frame:GetName() or "frame")
    return found
end

-- The two halves of a HookScript chain, so each gets its own payload.
local function callHandler(fn, secretArgs, nargs, f, event, ...)
    local hooks = rawget(f, "__hookParts")
    local parts = hooks and hooks[fn]
    if parts then
        if parts[1] then callHandler(parts[1], secretArgs, nargs, f, event, ...) end
        return callHandler(parts[2], secretArgs, nargs, f, event, ...)
    end
    if secretArgs and isAddonHandler(fn) then return fn(f, event, unpack(secretArgs, 1, nargs)) end
    return fn(f, event, ...)
end
function stub.FireEvent(event, ...)
    local unit = ...
    local nargs, secretArgs = 0, nil
    local spec = stub.secretEvents and stub.secretEvents[event]
    if spec and stub.PayloadSecret(spec, unit) then nargs, secretArgs = stub.SecretPayload(spec, ...) end
    local b = byEvent[event]
    if not b then return end
    local list = b.list
    -- A frame that registers for an event while that same event is being handed out
    -- does not hear it (no game source says; seen in game, `/dui lfgprobe
    -- whoname`: a frame registered inside a WHO_LIST_UPDATE handler missed it).
    -- stub.MidDispatch("hears") is the old way, for a test that must work either way.
    local upTo = stub.midDispatch ~= "hears" and registrations or math.huge
    if b.dirty then
        -- Creation order, as a scan of every widget would find them. Widgets
        -- from an earlier world (stub.Reset) drop out.
        local keep = {}
        for _, f in ipairs(list) do
            local i = frameIndex[f]
            if i and frames[i] == f then keep[#keep + 1] = f else b.set[f] = nil end
        end
        table.sort(keep, byAge)
        list, b.list, b.dirty = keep, keep, false
    end
    for i = 1, #list do
        local f = list[i]
        local at = f.__events[event]
        if at and at <= upTo and f.__scripts.OnEvent then
            local filter = f.__unitEvents[event]
            local pass = true
            if filter and #filter > 0 then
                pass = false
                -- stub.UnitEventsKeepPlayer: a group token registered while
                -- someone held it hears that player, wherever they are now.
                local kept = stub.unitEventsKeepPlayer and rawget(f, "__unitWho")
                kept = kept and kept[event]
                for i, u in ipairs(filter) do
                    local who = kept and kept[i]
                    if who then
                        if who == stub.units[unit] then pass = true end
                    elseif u == unit then
                        pass = true
                    end
                end
            end
            if pass then
                if secretArgs then callHandler(f.__scripts.OnEvent, secretArgs, nargs, f, event, ...)
                else f.__scripts.OnEvent(f, event, ...) end
            end
        end
    end
end

function stub.MidDispatch(mode)
    stub.midDispatch = mode
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function() stub.midDispatch = nil end
end

function stub.RunOnUpdate(frame, dt)
    local fn = frame.__scripts.OnUpdate
    if fn then fn(frame, dt) end
end

local timers = {}
_G.tinsert = table.insert
local function timerAfter(_, fn) timers[#timers + 1] = fn end
-- Tickers don't run on their own; stub.RunTickers() fires each once.
-- Each keeps its interval so tests/test_lag.lua can check none is faster than the fade's.
stub.tickers = {}
local function newTicker(interval, fn)
    local t = { fn = fn, interval = interval, Cancel = function(self) self.cancelled = true end }
    stub.tickers[#stub.tickers + 1] = t
    return t
end
-- stub.Reset restores these, since a test world may swap them (abworld's ticker).
function stub.ResetTimers()
    _G.C_Timer = type(_G.C_Timer) == "table" and _G.C_Timer or {}
    C_Timer.After, C_Timer.NewTicker = timerAfter, newTicker
end
stub.ResetTimers()
function stub.RunTickers()
    for _, t in ipairs(stub.tickers) do if not t.cancelled then t.fn() end end
end
-- Runs a window's fade-out (Motion.Vanish) to the end, leaving it hidden.
function stub.FinishFade(f)
    local owner = stub.feelOwner or rawget(_G, "DaylightUI")   -- DaylightMogul sets stub.feelOwner to its own copy of the window kit
    local Win = owner and owner.Win
    if f and Win and Win.Feel then Win.Feel.Settle(f) end   -- the window kit's moves (Windows/Feel.lua)
    local M = owner and owner.Motion
    if f and M and M.SettleFade then M.SettleFade(f) end   -- Motion.Vanish's fade, stepped on the kit's driver
    -- A copy of the kit that still fades with an animation group.
    local g = f and f.__duiMotion and f.__duiMotion.vanish
    if g and g:IsPlaying() then
        g.__playing = false
        local fn = g:GetScript("OnFinished")
        if fn then fn(g) end
    end
end
-- Runs only the timers already waiting, not the ones they start: a timer that
-- keeps starting itself again (a repeating beat) can be stepped one round at a time.
function stub.RunTimersOnce()
    local pending = timers
    timers = {}
    for _, fn in ipairs(pending) do fn() end
end
function stub.RunTimers()
    for _ = 1, 10 do
        if #timers == 0 then return end
        local pending = timers
        timers = {}
        for _, fn in ipairs(pending) do fn() end
    end
end

_G.InCombatLockdown = function() return stub.combat end
-- stub.shift, stub.ctrl, stub.alt: that key held.
_G.IsShiftKeyDown = function() return stub.shift == true end
_G.IsControlKeyDown = function() return stub.ctrl == true end
_G.IsAltKeyDown = function() return stub.alt == true end
-- The game's default modified clicks (Bindings.xml): CHATLINK and COMPAREITEMS are
-- Shift, DRESSUP is Ctrl, as a player who never changed them has.
_G.IsModifiedClick = _G.IsModifiedClick or function(action)
    if action == "CHATLINK" or action == "COMPAREITEMS" then return stub.shift == true end
    if action == "DRESSUP" then return stub.ctrl == true end
    return false
end
-- What the cursor holds: stub.cursor = { "spell", id } or nil.
_G.GetCursorInfo = function() local c = stub.cursor; if c then return c[1], c[2] end end
_G.ClearCursor = function() stub.cursor = nil end
-- Like the client, PLAYER_REGEN_DISABLED fires just before the lockdown, so its
-- handlers may still change protected frames (the setup guide hides its secure
-- Reload button there).
function stub.EnterCombat()
    stub.combat, stub.enteringCombat = true, true
    -- [group] and [group:...] keep their state until the fight ends, while unit
    -- tokens follow the roster. Seen in game.
    stub.frozenGroup = {}
    for c, v in pairs(stub.conditions) do
        if c == "group" or string.sub(c, 1, 6) == "group:" then stub.frozenGroup[c] = v end
    end
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    stub.enteringCombat = false
    stub.SetRestriction("Combat", true)
end
function stub.LeaveCombat()
    stub.combat, stub.frozenGroup = false, nil
    stub.SetRestriction("Combat", false)
    stub.RunDrivers()
    stub.FireEvent("PLAYER_REGEN_ENABLED")
end

-- ---------------------------------------------------------------------
-- Screen
-- ---------------------------------------------------------------------

-- UIParent fills the screen, so its size in UI units follows its scale:
-- 768 / scale tall, as wide as the screen's shape makes it.
local function sizeUIParent(ui)
    local s = ui.__scale or 1
    ui.__w = stub.physW / stub.physH * 768 / s
    ui.__h = 768 / s
end

-- The client changing the UI scale itself (its own slider, a new resolution).
function stub.SetScreen(physW, physH, uiScale)
    stub.physW, stub.physH, stub.uiScale = physW, physH, uiScale
    local ui = _G.UIParent
    if ui then
        ui.__scale = uiScale
        sizeUIParent(ui)
    end
end

-- An addon setting UIParent's scale resizes it the same way, but the client
-- fires no UI_SCALE_CHANGED for it (that event follows the uiScale CVar).
function stub.MakeUIParent()
    local ui = new("Frame", "UIParent")
    function ui:SetScale(s)
        Widget.SetScale(self, s)
        sizeUIParent(self)
    end
    return ui
end
_G.GetPhysicalScreenSize = function() return stub.physW, stub.physH end

-- ---------------------------------------------------------------------
-- Units. stub.units[token] = { name, class, isPlayer, reaction, tapped,
-- health, maxHealth, pct, power, maxPower, powerToken, classification,
-- raidTarget, cast = { name, texture, notInterruptible, duration },
-- channel = { ... } }
-- ---------------------------------------------------------------------

local function U(u) return stub.units[u] end
_G.UnitExists = function(u) return U(u) ~= nil end
_G.UnitGUID = function(u) local x = U(u); return x and x.guid end
-- minion = true marks an enemy pet or totem (the game's "minion" plates).
_G.UnitIsMinion = function(u) local x = U(u); return x ~= nil and x.minion == true end
_G.UnitName = function(u)
    local x = U(u)
    -- Retail: the second value is the realm of a unit from another realm.
    if x and stub.game == "retail" and u ~= "player" then return x.name, x.realm end
    if x then return x.name end
    if u == "player" then return stub.playerName end
end
stub.playerName = "Tester"
-- In this client the second value is a last name (units[u].lastName), not a realm.
-- On retail it is the realm: always for yourself, and only for a unit from
-- another realm (units[u].realm).
stub.playerRealm = "Stormrage"
_G.UnitFullName = function(u)
    local x = U(u)
    if stub.game == "retail" then
        if u == "player" then return (x and x.name) or stub.playerName, (x and x.realm) or stub.playerRealm end
        if x then return x.name, x.realm end
        return
    end
    if x then return x.name, x.lastName end
    if u == "player" then return stub.playerName end
end
-- classHidden = true makes the class a secret, as for enemy players in a battleground.
local CLASS_IDS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, DEATHKNIGHT = 6,
    SHAMAN = 7, MAGE = 8, WARLOCK = 9, MONK = 10, DRUID = 11, DEMONHUNTER = 12, EVOKER = 13 }
_G.UnitClassBase = function(u)
    local x = U(u)
    if not (x and x.class) then return end
    local id = CLASS_IDS[x.class] or 1
    if x.classHidden then return stub.Secret(x.class), stub.Secret(id) end
    return x.class, id
end
_G.UnitClass = function(u)
    -- The game refuses a missing unit (seen in game on a spare group tile).
    if u == nil then error("bad argument #1 to 'UnitClass' (Usage: local className, classFilename, classID = UnitClass(unit))", 2) end
    local token, id = UnitClassBase(u)
    if token ~= nil then return token, token, id end
end
_G.UnitIsPlayer = function(u) local x = U(u); if not x then return false end return x.isPlayer end
-- units[u].guid. The player has one even without a unit table, as with its name.
_G.UnitGUID = function(u)
    local x = U(u)
    if x then return x.guid or (u == "player" and stub.PLAYER_GUID or nil) end
    if u == "player" then return stub.PLAYER_GUID end
end
stub.PLAYER_GUID = "Player-1-0000TEST"
-- Per the game's docs, both take a secret GUID (AllowedWhenTainted) and a secret
-- one hands back secrets. The token is secret under identity restrictions
-- (SecretWhenUnitIdentityRestricted).
local function unitByGUID(g)
    for token, x in pairs(stub.units) do
        if type(x) == "table" and x.guid ~= nil and x.guid == g then return token, x end
    end
end
_G.UnitTokenFromGUID = function(g)
    if isSecret(g) then return nil end
    return (unitByGUID(g))
end
-- localizedClass, englishClass, localizedRace, englishRace, sex, name, realm.
_G.GetPlayerInfoByGUID = function(g)
    local secret = isSecret(g)
    local _, x = unitByGUID(secret and rawget(g, "__value") or g)
    if not (x and x.isPlayer ~= false and x.class) then return end
    local function v(a) return secret and stub.Secret(a) or a end
    return v(x.class), v(x.class), v("Human"), v("Human"), v(2), v(x.name or ""), v("")
end
_G.UnitReaction = function(u) local x = U(u); return x and x.reaction end
-- Whether the player can attack a unit: its own `attackable` flag, else an
-- unfriendly reaction (1-4), else a unit marked enemy.
_G.UnitCanAttack = function(_, u)
    local x = U(u)
    if not x then return false end
    if x.attackable ~= nil then return x.attackable == true end
    if type(x.reaction) == "number" then return x.reaction <= 4 end
    return x.enemy == true
end
_G.UnitIsTapDenied = function(u) local x = U(u); return x and x.tapped or false end
_G.UnitHealth = function(u) local x = U(u); return x and x.health or 0 end
-- In the client `unit` can't be nil here (UnitExists accepts nil, this doesn't).
_G.UnitHealthMax = function(u)
    if u == nil then error("bad argument #1 to 'UnitHealthMax' (Usage: local result = UnitHealthMax(unit))", 2) end
    local x = U(u)
    return x and x.maxHealth or 1
end
_G.UnitHealthMissing = function(u)
    local x = U(u)
    if not x then return 0 end
    return stub.Plain(x.maxHealth or 1) - stub.Plain(x.health or 0)
end
_G.UnitHealthPercent = function(u, _, curve)
    stub.lastCurve = curve
    local x = U(u)
    return x and x.pct or 0
end
_G.UnitPower = function(u, kind, unmodified)
    local x = U(u)
    -- A power kept by its type (retail's class resources): powers[type] is the
    -- raw amount, shown in whole points of powerMods[type] unless unmodified.
    if x and x.powers and kind ~= nil and x.powers[kind] ~= nil then
        local mod = x.powerMods and x.powerMods[kind] or 1
        if unmodified or mod == 1 then return x.powers[kind] end
        return math.floor(x.powers[kind] / mod)
    end
    if kind == 0 then return x and x.mana or 0 end
    -- A warrior's combo point (power 4) is the Overpower window on Forever.
    if kind == 4 and x and (x.comboPoints ~= nil or x.class == "WARRIOR") then return x.comboPoints or 0 end
    return x and x.power or 0
end
-- Your attack dodged, as the game tells it on Forever: the target's DODGE and,
-- a moment later, a warrior's combo point (the Overpower window).
function stub.MyDodge(before)
    stub.FireEvent("UNIT_COMBAT", "target", "DODGE", "", 0, 1)
    if before then stub.Advance(before) end
    local me = stub.units.player
    me.comboPoints = (me.comboPoints or 0) + 1
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
end
-- The combo point gone: Overpower spent or its window over.
function stub.ComboGone()
    stub.units.player.comboPoints = 0
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
end
_G.UnitPowerMax = function(u, kind)
    local x = U(u)
    if x and x.maxPowers and kind ~= nil and x.maxPowers[kind] ~= nil then return x.maxPowers[kind] end
    if kind == 0 then return x and x.maxMana or 1 end
    return x and x.maxPower or 1
end
_G.UnitPowerType = function(u) local x = U(u); return x and x.powerType or 0, x and x.powerToken or "MANA" end
_G.UnitClassification = function(u) local x = U(u); return x and x.classification or "normal" end
-- A creature's kind as the game names it ("Beast"), and its id.
_G.UnitCreatureType = function(u)
    local x = U(u)
    if x then return x.creatureType, x.creatureTypeID end
end
-- Every kind of creature by id, plain at any time.
local CREATURE_TYPES = { "Beast", "Dragonkin", "Demon", "Elemental", "Giant", "Undead", "Humanoid", "Critter",
    "Mechanical", "Not specified", "Totem", "Non-combat Pet", "Gas Cloud" }
_G.C_CreatureInfo = _G.C_CreatureInfo or {}
_G.C_CreatureInfo.GetCreatureTypeIDs = function()
    local ids = {}
    for id in ipairs(CREATURE_TYPES) do ids[id] = id end
    return ids
end
_G.C_CreatureInfo.GetCreatureTypeInfo = function(id)
    return CREATURE_TYPES[id] and { creatureTypeID = id, name = CREATURE_TYPES[id] } or nil
end
-- A pet's family as the game names it, and its id (CreatureFamily: Imp 23,
-- Voidwalker 16, Succubus 17, Felhunter 15). Refuses a missing unit.
_G.UnitCreatureFamily = function(u)
    if u == nil then error("bad argument #1 to 'UnitCreatureFamily' (Usage: local name, id = UnitCreatureFamily(unit))", 2) end
    local x = U(u)
    if x then return x.family, x.familyID end
end
_G.UnitIsBossMob = function(u) local x = U(u); return x ~= nil and x.boss == true end
_G.GetRaidTargetIndex = function(u) local x = U(u); return x and x.raidTarget end
_G.GetComboPoints = function() return stub.comboPoints or 0 end
_G.UnitCastingInfo = function(u)
    local x = U(u); local c = x and x.cast
    if not c then return end   -- no cast: the client returns nothing at all, not a nil
    return c.name, c.name, c.texture, c.from or 0, c.to or 0, c.tradeSkill or false, 1, c.notInterruptible, c.spellID or 1
end
-- The client's own duration objects (C_DurationUtil.CreateDuration): a span on
-- GetTime's clock, plain when an addon made it. When handed over secret (copied
-- by a secret-returning call, such as UnitCastingDuration for another unit in a
-- boss fight), its getters return secrets. A text can still show them, and the
-- object never does math on a secret itself.
_G.C_DurationUtil = {
    CreateDuration = function()
        local d = { s = 0, e = 0 }
        local function read(self)
            local s, e = rawget(self, "s"), rawget(self, "e")
            return stub.Plain(s), stub.Plain(e), isSecret(s) or isSecret(e)
        end
        local function answer(v, secret) if secret then return stub.Secret(v) end return v end
        function d:SetTimeSpan(s, e) self.s, self.e = s, e end
        function d:SetTimeFromStart(s, len) self.s, self.e = s, stub.Plain(s) + stub.Plain(len) end
        function d:GetStartTime() local s, _, sec = read(self) return answer(s, sec) end
        function d:GetEndTime() local _, e, sec = read(self) return answer(e, sec) end
        function d:GetTotalDuration() local s, e, sec = read(self) return answer(e - s, sec) end
        function d:GetElapsedDuration() local s, _, sec = read(self) return answer(math.max(0, GetTime() - s), sec) end
        function d:GetRemainingDuration() local _, e, sec = read(self) return answer(math.max(0, e - GetTime()), sec) end
        return d
    end,
}
_G.UnitChannelInfo = function(u)
    local x = U(u); local c = x and x.channel
    if not c then return end   -- no cast: the client returns nothing at all, not a nil
    -- displayName can be missing on a mob's channel; the game's own bar tests the first value.
    local shown = c.displayName
    if shown == nil then shown = c.name elseif shown == false then shown = nil end
    return c.name, shown, c.texture, c.from or 0, c.to or 0, false, c.notInterruptible, c.spellID or 1
end
_G.UnitCastingDuration = function(u) local x = U(u); return x and x.cast and x.cast.duration end
_G.UnitChannelDuration = function(u) local x = U(u); return x and x.channel and x.channel.duration end
function stub.Duration(remaining) return { GetRemainingDuration = function() return remaining end } end

-- ---------------------------------------------------------------------
-- Constants and small globals
-- ---------------------------------------------------------------------

_G.CurveConstants = { ScaleTo100 = "ScaleTo100" }
_G.Enum = {
    StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 },
    StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 },
    -- The game's values (AuraContainerSharedDocumentation.lua).
    CustomAuraButtonDispelTypeTextureStyle = { Border = 0, BorderWithIcon = 1, Icon = 2, PreserveAsset = 3, CustomAsset = 4 },
    CustomAuraButtonDispelTypeStealableFilter = { Stealable = 0, NotStealable = 1 },
}
_G.AuraContainerSortMethod = { Default = 0, BigDefensive = 1, UnitFrameDebuff = 2, ImportantOnly = 3, Expiration = 4,
    ExpirationOnly = 5, Name = 6, NameOnly = 7, AuraInstanceIDOnly = 8 }
_G.AuraContainerSortDirection = { Normal = 0, Reverse = 1 }
-- Blizzard_AuraContainerShared.lua
_G.AuraContainerItemEnchantmentSlot = { MainHand = 0, OffHand = 1, Ranged = 2 }
_G.AuraContainerItemEnchantmentSortMethod = { Slot = 0, Duration = 1 }
_G.CustomAuraContainerItemEnchantmentPlacement = { BeforeAuraGroups = 0, AfterAuraGroups = 1 }
_G.AnchorUtil = { FlowDirection = { Left = 0, Right = 1, Up = 2, Down = 3 } }
-- The client's number formatter. It just keeps the rules it was given.
_G.C_StringUtil = { CreateNumericRuleFormatter = function()
    return { SetBreakpoints = function(self, steps) self.steps = steps end }
end }
Enum.NumericRuleFormatRounding = { Down = 0, Up = 1, Nearest = 2 }
-- Addon restrictions (RestrictedActionsDocumentation.lua): combat, a boss
-- encounter, a keystone, a PvP match, a restricted map, chat lockdown.
-- stub.SetRestriction("PvPMatch", true) enters one and fires
-- ADDON_RESTRICTION_STATE_CHANGED. Like the client, IsAddOnRestrictionActive
-- answers false while that event is being dispatched.
Enum.AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 }
Enum.AddOnRestrictionState = { Inactive = 0, Activating = 1, Active = 2 }
stub.restrictions = {}
_G.C_RestrictedActions = {
    IsAddOnRestrictionActive = function(t)
        return not stub.inRestrictionDispatch and stub.restrictions[t] == true
    end,
    GetAddOnRestrictionState = function(t)
        if stub.inRestrictionDispatch then return Enum.AddOnRestrictionState.Inactive end
        return stub.restrictions[t] and Enum.AddOnRestrictionState.Active or Enum.AddOnRestrictionState.Inactive
    end,
}
-- kind is "party", "raid", "pvp", "arena", "scenario", or nil for the open world.
-- This only sets it. The game announces it with PLAYER_ENTERING_WORLD (a loading
-- screen) or ZONE_CHANGED_NEW_AREA, which a test fires itself.
function stub.SetInstance(kind) stub.instance = kind end

-- C_NamePlate.GetNamePlateForUnit takes a plain token only: a chained one
-- ("targettarget", "focustarget", "nameplate2target") or an arena one
-- ("arena2") errors in the client.
-- A test's own GetNamePlateForUnit calls this first.
function stub.CheckPlateUnit(unit)
    if type(unit) ~= "string" then return end
    if #unit > 6 and unit:sub(-6) == "target" then
        error("bad argument #1 to 'get' (Target-of-target unit tokens are not allowed for this call. - Usage: local nameplate = C_NamePlate.GetNamePlateForUnit(unitToken [, includeForbidden]))", 2)
    end
    if unit:find("^arena%d+$") then
        error("bad argument #1 to 'get' (Arena<n> unit tokens are not allowed for this call. - Usage: local nameplate = C_NamePlate.GetNamePlateForUnit(unitToken [, includeForbidden]))", 2)
    end
end

function stub.SetRestriction(name, on)
    local t = assert(Enum.AddOnRestrictionType[name], name)
    if (stub.restrictions[t] == true) == (on and true or false) then return end
    stub.restrictions[t] = on and true or nil
    local S = Enum.AddOnRestrictionState
    stub.inRestrictionDispatch = true
    local ok, err = pcall(stub.FireEvent, "ADDON_RESTRICTION_STATE_CHANGED", t, on and S.Activating or S.Inactive)
    stub.inRestrictionDispatch = false
    if not ok then error(err, 0) end
end
-- Auras are secret (and aura buttons locked) in combat and under any restriction
-- except chat lockdown.
function stub.AurasRestricted()
    if stub.combat then return true end
    for t in pairs(stub.restrictions) do
        if t ~= Enum.AddOnRestrictionType.Chat then return true end
    end
    return false
end
_G.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
-- The client's thousands separator: 1200 -> "1,200". It accepts a secret
-- (AllowedWhenTainted) and returns a secret string.
-- Below 1000 a fraction keeps two decimals ("335.27") unless `natural` is true.
-- The game's old Lua version did this, and the client's docs keep the switch.
_G.BreakUpLargeNumbers = function(v, natural)
    if isSecret(v) then return stub.Secret(BreakUpLargeNumbers(rawget(v, "__value"), natural)) end
    if not natural and v < 1000 and v ~= math.floor(v) then
        return string.format("%.2f", math.floor(v * 100) / 100)
    end
    local s = tostring(math.floor(v))
    local n
    repeat s, n = s:gsub("^(%-?%d+)(%d%d%d)", "%1,%2") until n == 0
    return s
end

-- The client's XP chat lines, English, word for word from its GlobalStrings.
for k, v in pairs({
    COMBATLOG_XPGAIN_FIRSTPERSON = "%s dies, you gain %d experience.",
    COMBATLOG_XPGAIN_FIRSTPERSON_GROUP = "%s dies, you gain %d experience. (+%d group bonus)",
    COMBATLOG_XPGAIN_FIRSTPERSON_RAID = "%s dies, you gain %d experience. (-%d raid penalty)",
    COMBATLOG_XPGAIN_FIRSTPERSON_UNNAMED = "You gain %d experience.",
    COMBATLOG_XPGAIN_FIRSTPERSON_UNNAMED_GROUP = "You gain %d experience. (+%d group bonus)",
    COMBATLOG_XPGAIN_FIRSTPERSON_UNNAMED_RAID = "You gain %d experience. (-%d raid penalty)",
    COMBATLOG_XPGAIN_EXHAUSTION1 = "%s dies, you gain %d experience. (%s exp %s bonus)",
    COMBATLOG_XPGAIN_EXHAUSTION1_GROUP = "%s dies, you gain %d experience. (%s exp %s bonus, +%d group bonus)",
    COMBATLOG_XPGAIN_EXHAUSTION1_RAID = "%s dies, you gain %d experience. (%s exp %s bonus, -%d raid penalty)",
    COMBATLOG_XPGAIN_EXHAUSTION2 = "%s dies, you gain %d experience. (%s exp %s bonus)",
    COMBATLOG_XPGAIN_EXHAUSTION2_GROUP = "%s dies, you gain %d experience. (%s exp %s bonus, +%d group bonus)",
    COMBATLOG_XPGAIN_EXHAUSTION2_RAID = "%s dies, you gain %d experience. (%s exp %s bonus, -%d raid penalty)",
    COMBATLOG_XPGAIN_EXHAUSTION4 = "%s dies, you gain %d experience. (%s exp %s penalty)",
    COMBATLOG_XPGAIN_EXHAUSTION4_GROUP = "%s dies, you gain %d experience. (%s exp %s penalty, +%d group bonus)",
    COMBATLOG_XPGAIN_EXHAUSTION4_RAID = "%s dies, you gain %d experience. (%s exp %s penalty, -%d raid penalty)",
    COMBATLOG_XPGAIN_EXHAUSTION5 = "%s dies, you gain %d experience. (%s exp %s penalty)",
    COMBATLOG_XPGAIN_EXHAUSTION5_GROUP = "%s dies, you gain %d experience. (%s exp %s penalty, +%d group bonus)",
    COMBATLOG_XPGAIN_EXHAUSTION5_RAID = "%s dies, you gain %d experience. (%s exp %s penalty, -%d raid penalty)",
    COMBATLOG_XPGAIN_QUEST = "You gain %d experience. (%s exp %s bonus)",
    ERR_ZONE_EXPLORED_XP = "Discovered %s: %d experience gained",
}) do _G[k] = v end

-- The client's shortener accepts secret values, and so does this fake.
-- With break points from CreateAbbreviateConfig it follows them like the client:
-- the first tier the value reaches, cut to its divisors.
-- A config refuses a tier at 0 or below (RequiresRestrictedAbbreviationBreakpoints,
-- seen in game). Break points handed straight to the shortener (`breakpointData`)
-- have no such rule, so a tier at 0 works there.
_G.CreateAbbreviateConfig = function(tiers)
    for _, b in ipairs(tiers) do
        if b.breakpoint <= 0 then error("CreateAbbreviateConfig: invalid breakpoint", 2) end
    end
    return { tiers = tiers }
end
_G.AbbreviateNumbers = function(v, options)
    -- A secret in, a secret string out.
    if isSecret(v) then return stub.Secret(AbbreviateNumbers(rawget(v, "__value"), options)) end
    local tiers = options and (options.config and options.config.tiers or options.breakpointData)
    if tiers then
        for _, b in ipairs(tiers) do
            if v >= b.breakpoint then
                local n = math.floor(v / b.significandDivisor) / b.fractionDivisor
                local s = n == math.floor(n) and string.format("%d", n) or tostring(n)
                return s .. b.abbreviation
            end
        end
        return tostring(v)     -- no tier reached: the client returns the number as is
    end
    if v >= 1000 then return string.format("%.1fK", v / 1000) end
    return tostring(v)
end
_G.RAID_CLASS_COLORS = {
    MAGE = { r = 0.25, g = 0.78, b = 0.92 }, HUNTER = { r = 0.67, g = 0.83, b = 0.45 }, PRIEST = { r = 1, g = 1, b = 1 },
}
-- Accepts a secret class (AllowedWhenTainted), and the color then comes back as
-- secret numbers.
_G.C_ClassColor = { GetClassColor = function(name)
    local v = isSecret(name) and rawget(name, "__value") or name
    local c = RAID_CLASS_COLORS[v]
    if not c then return nil end
    if isSecret(name) then return { r = stub.Secret(c.r), g = stub.Secret(c.g), b = stub.Secret(c.b) } end
    return { r = c.r, g = c.g, b = c.b }
end }
_G.PowerBarColor = { MANA = { r = 0, g = 0, b = 1 }, RAGE = { r = 1, g = 0, b = 0 }, ENERGY = { r = 1, g = 1, b = 0 } }
-- Macro conditions, parsed like the client: "[a,b][c] value; ...; default".
-- Brackets side by side mean "or", commas inside one mean "and", and "no" in
-- front negates a condition. Conditions come from stub.conditions, except
-- [group], which is frozen at the start of a fight (stub.EnterCombat).
-- "@unit,exists" asks the unit.
local function conditionValue(c)
    if stub.frozenGroup and (c == "group" or string.sub(c, 1, 6) == "group:") then return stub.frozenGroup[c] end
    return stub.conditions[c]
end
local function condition(c)
    if c == "" then return true end
    -- "form:1/3" matches any of them, as the client reads a slash.
    local name, list = string.match(c, "^(%a+):(.+/.+)$")
    if name then
        for one in string.gmatch(list, "[^/]+") do
            if condition(name .. ":" .. one) then return true end
        end
        return false
    end
    local v = conditionValue(c)
    if v == nil and string.sub(c, 1, 2) == "no" then return not conditionValue(string.sub(c, 3)) end
    return v == true
end
_G.SecureCmdOptionParse = function(rule)
    for clause in string.gmatch(rule .. ";", "([^;]*);") do
        clause = clause:match("^%s*(.-)%s*$")
        if clause ~= "" then
            local pass, value = true, clause
            if string.sub(clause, 1, 1) == "[" then
                pass = false
                value = string.gsub(clause, "%b[]", function(group)
                    local all, unit = true, nil
                    for c in string.gmatch(string.sub(group, 2, -2) .. ",", "([^,]*),") do
                        c = c:match("^%s*(.-)%s*$")
                        if string.sub(c, 1, 1) == "@" then
                            unit = string.sub(c, 2)
                        elseif c == "exists" and unit then
                            if not UnitExists(unit) then all = false end
                        elseif not condition(c) then
                            all = false
                        end
                    end
                    if all then pass = true end
                    return ""
                end)
                value = value:match("^%s*(.-)%s*$")
            end
            if pass then return value end
        end
    end
end

local function blockedInCombat(what)
    if stub.secure and stub.combat and not stub.enteringCombat and (stub.inSecure or 0) == 0 then
        error("ADDON_ACTION_BLOCKED: " .. what, 3)
    end
end

-- State drivers record their rule. In secure mode they also run, now and whenever
-- stub.SetConditions changes the conditions. "visibility" shows or hides the frame;
-- any other state sets "state-<name>", which runs the frame's _onstate-<name> snippet.
_G.RegisterStateDriver = function(f, state, cond)
    blockedInCombat("RegisterStateDriver")
    f.__stateDriver = f.__stateDriver or {}
    f.__stateDriver[state] = cond
    if stub.secure then
        stub.drivers[f] = true
        stub.RunDriver(f, state)
    end
end
_G.UnregisterStateDriver = function(f, state)
    blockedInCombat("UnregisterStateDriver")
    if f.__stateDriver then f.__stateDriver[state] = nil end
end

function stub.RunDriver(f, state)
    local rule = f.__stateDriver and f.__stateDriver[state]
    if not rule then return end
    local value = SecureCmdOptionParse(rule)
    stub.inSecure = (stub.inSecure or 0) + 1
    local ok, err = pcall(function()
        if state == "visibility" then
            if value == "show" then f:Show() elseif value == "hide" then f:Hide() end
        else
            f:SetAttribute("state-" .. state, value)
        end
    end)
    stub.inSecure = stub.inSecure - 1
    if not ok then error(err, 0) end
end

function stub.RunDrivers()
    for f in pairs(stub.drivers) do
        for state in pairs(f.__stateDriver or {}) do stub.RunDriver(f, state) end
    end
end

function stub.SetConditions(t)
    stub.conditions = t or {}
    stub.RunDrivers()
end

-- Snippets run as real Lua in a small restricted environment. self is a handle
-- with a few methods (no CallMethod), plus the snippet's arguments and a short
-- list of globals. Anything else errors, so a call the client wouldn't allow
-- fails the test.
stub.RESTRICTED_GLOBALS = { tonumber = tonumber, tostring = tostring, type = type, math = math,
                            string = string, format = string.format, select = select }
stub.RESTRICTED_GLOBALS.GetActionInfo = function(slot) return GetActionInfo(slot) end
stub.RESTRICTED_GLOBALS.IsModifiedClick = function(action) return IsModifiedClick(action) end
-- RestrictedEnvironment.lua: the controller's buttons down now (C_GamePad.GetDeviceMappedState).
stub.RESTRICTED_GLOBALS.GetGamePadState = function()
    return C_GamePad and C_GamePad.GetDeviceMappedState and C_GamePad.GetDeviceMappedState() or nil
end
-- RestrictedEnvironment.lua gives snippets GetShapeshiftForm directly: the form
-- you're in by its place on the stance bar, 0 for none ([form:N] here).
stub.RESTRICTED_GLOBALS.GetShapeshiftForm = function()
    for k, on in pairs(stub.conditions or {}) do
        local n = on and string.match(k, "^form:(%d+)$")
        if n then return tonumber(n) end
    end
    return 0
end
-- Daylight UI's question box (DUI.Widgets.Ask): the key of the question it's
-- asking now, or nil; answer it; or click its secure Reload as the player would.
function stub.Asked()
    local W = _G.DaylightUI and _G.DaylightUI.Widgets
    local spec = W and W.Asking and W.Asking()
    return spec and spec.key
end
function stub.Answer(yes) _G.DaylightUI.Widgets.Answer(yes) end
-- Says No to every question up or waiting, so a test starts with none.
function stub.Dismiss()
    for _ = 1, 20 do
        if not stub.Asked() then return end
        stub.Answer(false)
    end
end
-- Types text into the question box's text box, then says yes.
function stub.Reply(text)
    _G.DaylightUIAsk.input:SetText(text)
    stub.Answer(true)
end
function stub.AskText()
    local spec = _G.DaylightUI.Widgets.Asking()
    return spec and spec.text or ""
end
function stub.ClickReload()
    local b = _G.DaylightUIAskReload
    assert(b and b:IsShown(), "no Reload button up")
    stub.hardware = (stub.hardware or 0) + 1
    local ok, err = pcall(stub.SecureClick, b, "LeftButton", false)
    stub.hardware = stub.hardware - 1
    if not ok then error(err, 0) end
end

-- A macro's /click on a SecureActionButtonTemplate button with type "attribute",
-- as the game does it. "/click Name" with no more words is Click("LeftButton",
-- false), the up half only (SlashCommands.lua). SecureActionButton_OnClick then
-- acts on the down half when the button's "useOnKeyDown" says so, else when the
-- CVar ActionButtonUseKeyDown is on (on by default: stub.keyDownCVar false turns
-- it off), and on the up half otherwise (SecureTemplates.lua). The action is
-- SECURE_ACTIONS.attribute: the name and value go onto attribute-frame (else the
-- button itself) in the secure world. The button's OnClick scripts and hooks run
-- either way, as a wrapped script's snippet does. PreClick and PostClick run
-- around it, as the client's Click does. Type "macro" runs its macrotext: /reload
-- (ReloadUI, which a secure click may call), else a one-line command through
-- SlashCmdList and its SLASH_<KEY>n words, inside the secure world. Attributes
-- read the button's own first (type1/macrotext1 for the left button).
local function slashLine(text)
    local cmd, rest = string.match(text, "^(/%S+)%s*(.-)$")
    if not cmd then return end
    for key, fn in pairs(_G.SlashCmdList or {}) do
        for n = 1, 9 do
            local word = _G["SLASH_" .. key .. n]
            if word == nil then break end
            if string.lower(word) == string.lower(cmd) then return fn(rest) end
        end
    end
    -- Chat-type words aren't in SlashCmdList: the macro's edit box sends them
    -- (ChatEdit_ParseText, then SendChatMessage from the game's own code).
    for _, w in ipairs({ "/i", "/instance" }) do
        if string.lower(cmd) == w and rest ~= "" and C_ChatInfo and C_ChatInfo.SendChatMessage then
            return C_ChatInfo.SendChatMessage(rest, "INSTANCE_CHAT")
        end
    end
end
function stub.SecureClick(b, button, down)
    button = button or "LeftButton"
    down = down == true
    local pre = b:GetScript("PreClick")
    if pre then pre(b, button, down) end
    -- The template's own OnClick does the secure part, so a snippet wrapped round
    -- it (Wrapped_Click) runs first and can still change the attributes.
    -- A snippet returning false stops the click there; PostClick still comes.
    for _, run in ipairs(b.__wrappedClick or {}) do
        if run(b, button, down) == false then
            local post = b:GetScript("PostClick")
            if post then post(b, button, down) end
            return
        end
    end
    local keyDown = b:GetAttribute("useOnKeyDown")
    if keyDown == nil then keyDown = stub.keyDownCVar ~= false end
    local acts = (down and keyDown) or (not down and not keyDown)
    stub.inSecure = (stub.inSecure or 0) + 1
    local ok, err = pcall(function()
        local suffix = button == "RightButton" and "2" or "1"
        -- SecureButton_GetModifiedAttribute: the keys held make a prefix
        -- (SecureButton_GetModifierPrefix: alt-ctrl-shift-), and the client looks
        -- up prefix..name..suffix, *name..suffix, prefix..name*, *name*, then name.
        -- So "type1" is an unmodified left click only: Shift-click finds nothing.
        -- ATTRIBUTE_NOOP ("") reads as nil.
        local prefix = ""
        if IsShiftKeyDown() then prefix = "shift-" .. prefix end
        if IsControlKeyDown and IsControlKeyDown() then prefix = "ctrl-" .. prefix end
        if IsAltKeyDown and IsAltKeyDown() then prefix = "alt-" .. prefix end
        local function attr(name)
            local v
            for _, key in ipairs({ prefix .. name .. suffix, "*" .. name .. suffix, prefix .. name .. "*", "*" .. name .. "*", name }) do
                v = b:GetAttribute(key)
                if v ~= nil then break end
            end
            if v == "" then v = nil end
            return v
        end
        -- SecureCmdItemParse (ChatFrameUtil.lua): "bag slot" names that bag item.
        -- /use then hands it to SecureCmdUseItem, which is UseContainerItem for a
        -- bag item (SlashCommands.lua): what the bag's own right click does.
        local function useBagItem(item)
            local bag, slot = string.match(item or "", "^(%d+)%s+(%d+)$")
            if bag and C_Container and C_Container.UseContainerItem then
                C_Container.UseContainerItem(tonumber(bag), tonumber(slot))
            end
        end
        if acts and attr("type") == "macro" then
            local text = attr("macrotext")
            local useItem = type(text) == "string" and string.match(text, "^/use%s+(%d+%s+%d+)$")
            -- /use with an item (SlashCommands.lua): only when the client has the
            -- item's info loaded, else the word is taken for a spell's name.
            local named = type(text) == "string" and string.match(text, "^/use%s+(item:%d+)$")
            if named then
                if C_Item.GetItemInfo and C_Item.GetItemInfo(named) and C_Item.UseItemByName then C_Item.UseItemByName(named) end
            elseif text == "/reload" then ReloadUI()
            elseif useItem then useBagItem(useItem)
            elseif type(text) == "string" then
                -- A macro runs its lines one after another. stub.inMacro says a
                -- call runs from a macro: some calls refuse that (stub.NotFromMacro).
                stub.inMacro = (stub.inMacro or 0) + 1
                local okm, errm = pcall(function()
                    for line in string.gmatch(text, "[^\n]+") do slashLine(line) end
                end)
                stub.inMacro = stub.inMacro - 1
                if not okm then error(errm, 0) end
            end
        end
        -- SECURE_ACTIONS.click: clicks the "clickbutton" frame. A disabled
        -- button's Click does nothing.
        if acts and attr("type") == "click" then
            local d = attr("clickbutton")
            if type(d) == "table" and d.Click and not (d.IsEnabled and not d:IsEnabled()) then d:Click(button) end
        end
        -- SECURE_ACTIONS.item (SecureTemplates.lua): an item that can be worn and
        -- isn't is equipped by name, whatever else it does; anything else is used.
        if acts and attr("type") == "item" then
            local item = attr("item")
            local bag, slot = string.match(item or "", "^(%d+)%s+(%d+)$")
            local name = bag and C_Container and C_Container.GetContainerItemLink
                and C_Container.GetContainerItemLink(tonumber(bag), tonumber(slot)) or item
            if name and C_Item and C_Item.IsEquippableItem and C_Item.IsEquippableItem(name)
                and not (C_Item.IsEquippedItem and C_Item.IsEquippedItem(name)) then
                if C_Item.EquipItemByName then C_Item.EquipItemByName(name) end
            elseif bag then
                useBagItem(item)
            elseif name and C_Item and C_Item.UseItemByName then
                C_Item.UseItemByName(name)   -- SecureCmdUseItem: anything but a slot, by name
            end
        end
        -- SECURE_ACTIONS.toy, teleporthome, returnhome (SecureTemplates.lua).
        if acts and attr("type") == "toy" and tonumber(attr("toy")) and UseToy then UseToy(tonumber(attr("toy"))) end
        if acts and attr("type") == "teleporthome" then
            local hood, house, plot = attr("house-neighborhood-guid"), attr("house-guid"), tonumber(attr("house-plot-id"))
            if hood and house and plot then C_Housing.TeleportHome(hood, house, plot) end
        end
        if acts and attr("type") == "returnhome" then C_Housing.ReturnAfterVisitingHouse() end
        -- SECURE_ACTIONS.action reads the button's "popup" before anything else. An
        -- addon's button only has one an addon wrote, so all the click does from
        -- there is tainted: the tray's casts, and UseAction in a fight, are refused.
        if acts and attr("type") == "action" and stub.slots then
            local action = b:CalculateAction()
            local kind = GetActionInfo(action)
            local bad = rawget(b, "popup") ~= nil and not b.__game
            if kind == "flyout" then
                if bad then stub.errors[#stub.errors + 1] = "ADDON_ACTION_FORBIDDEN: CastSpellByID() from the flyout tray" end
            elseif bad and stub.combat then
                stub.errors[#stub.errors + 1] = "ADDON_ACTION_BLOCKED: UseAction()"
            end
        end
        -- Type "spell": a test world that cares what a cast does sets stub.CastSpell.
        -- SECURE_ACTIONS.spell casts on the click's modified "unit" (nil = the target).
        if acts and attr("type") == "spell" and stub.CastSpell then stub.CastSpell(attr("spell"), attr("unit")) end
        -- OnActionButtonClick: a spell that just put the hand up for an item gets
        -- the button's target-bag and target-slot item (UseContainerItem).
        local canTarget = (type(SpellCanTargetItem) == "function" and SpellCanTargetItem())
            or (type(SpellCanTargetItemID) == "function" and SpellCanTargetItemID())
        if acts and canTarget then
            local bag, slot = attr("target-bag"), attr("target-slot")
            if slot and bag and C_Container and C_Container.UseContainerItem then C_Container.UseContainerItem(bag, slot) end
        end
        if acts and b:GetAttribute("type") == "attribute" then
            local frame = b:GetAttribute("attribute-frame") or b
            local name = b:GetAttribute("attribute-name")
            local value = b:GetAttribute("attribute-value")
            if name then frame:SetAttribute(name, value) end
        end
    end)
    stub.inSecure = stub.inSecure - 1
    if not ok then error(err, 0) end
    local fn = b:GetScript("OnClick")
    b.__wrapsRan = true
    local okc, errc = pcall(function() if fn then fn(b, button, down) end end)
    b.__wrapsRan = nil
    if not okc then error(errc, 0) end
    for _, run in ipairs(b.__wrappedAfter or {}) do run(b, button, down) end
    local post = b:GetScript("PostClick")
    if post then post(b, button, down) end
end
local SNIPPET_ARGS = { self = true, newstate = true, stateid = true, message = true, scriptid = true, name = true, value = true,
                       delta = true, button = true, down = true, owner = true }
local HANDLE_METHODS = { "SetAttribute", "GetAttribute", "Show", "Hide", "IsShown", "GetID", "GetName", "EnableMouse",
                         "ClearAllPoints", "SetWidth", "SetHeight", "GetWidth", "GetHeight", "SetScale", "GetScale" }
local handle
-- As in RestrictedFrames.lua, a handle only reaches protected frames in a fight
-- (GetHandleFrame: "Invalid frame handle"), so a snippet can't read or change an
-- addon frame that isn't secure.
local function handleFrame(f)
    if stub.combat and not protectedTree(f) then error("restricted: Invalid frame handle", 3) end
    return f
end
-- HANDLE:SetPoint. The frame it hangs on must be a handle (protected), "$parent",
-- "$screen" or nil.
local function handlePoint(f, point, rel, relPoint, x, y)
    if type(relPoint) == "number" then relPoint, x, y = nil, relPoint, x end
    relPoint = relPoint or point
    local real
    if type(rel) == "table" and rawget(rel, "__frame") then
        real = rel.__frame
        assert(protectedTree(real), "restricted: Invalid relative frame handle")
    elseif rel == "$parent" then
        real = f.__parent
    elseif rel == nil or rel == "$screen" then
        real = nil
    else
        error("restricted: Invalid relative frame id '" .. tostring(rel) .. "'", 3)
    end
    f:SetPoint(point, real, relPoint, tonumber(x) or 0, tonumber(y) or 0)
end
handle = function(f)
    local h = { __frame = f }
    for _, m in ipairs(HANDLE_METHODS) do h[m] = function(_, ...) local fr = handleFrame(f); return fr[m](fr, ...) end end
    h.SetPoint = function(_, ...) handlePoint(handleFrame(f), ...) end
    h.SetParent = function(_, to)
        assert(type(to) == "table" and rawget(to, "__frame"), "restricted: Invalid frame handle for SetParent")
        handleFrame(f):SetParent(handleFrame(to.__frame))
    end
    h.GetFrameRef = function(_, label)
        local ref = f.__attrs["frameref-" .. label]
        return ref and handle(ref)
    end
    -- Override bindings owned by this frame (priority only, like the game's).
    h.SetBindingClick = function(_, priority, key, target, button)
        if type(target) == "table" and rawget(target, "__frame") then target = target.__frame:GetName() end
        assert(type(target) == "string", "restricted: Invalid click target name")
        SetOverrideBindingClick(handleFrame(f), priority, key, target, button)
    end
    h.SetBinding = function(_, priority, key, command)
        assert(type(command) == "string", "restricted: Invalid binding command")
        SetOverrideBinding(handleFrame(f), priority, key, command)
    end
    h.ClearBinding = function(_, key) SetOverrideBinding(handleFrame(f), true, key, nil) end
    h.ClearBindings = function() ClearOverrideBindings(handleFrame(f)) end
    -- The frame's own snippet (an attribute), run in its own environment.
    h.RunAttribute = function(_, attr)
        local code = handleFrame(f).__attrs[attr]
        assert(type(code) == "string", "restricted: Invalid snippet body")
        stub.RunSnippet(f, code)
    end
    -- A frame method run insecure (CallMethod_inner in RestrictedFrames.lua uses forceinsecure).
    h.CallMethod = function(_, method, ...)
        local fn = f[method]
        assert(type(fn) == "function", "Invalid method '" .. tostring(method) .. "'")
        local keep = stub.inSecure
        stub.inSecure = 0
        local ok, err = pcall(fn, f, ...)
        stub.inSecure = keep
        if not ok then error(err, 0) end
    end
    h.ChildUpdate = function(_, id, message)
        for _, child in ipairs(stub.Children(f)) do
            local code = child.__attrs["_childupdate-" .. tostring(id)] or child.__attrs["_childupdate"]
            if type(code) == "string" then stub.RunSnippet(child, code, { scriptid = id, message = message }) end
        end
    end
    return setmetatable(h, { __index = function(_, k)
        error("restricted: a frame handle has no " .. tostring(k), 2)
    end })
end
function stub.RunSnippet(f, code, args)
    local env = setmetatable({}, { __index = function(_, k)
        if SNIPPET_ARGS[k] then return nil end
        local v = stub.RESTRICTED_GLOBALS[k]
        if v == nil then error("restricted: " .. tostring(k) .. " isn't allowed in a snippet", 2) end
        return v
    end })
    env.self = handle(f)
    for k, v in pairs(args or {}) do env[k] = v end
    local chunk = assert(loadstring(code, "snippet"))
    setfenv(chunk, env)
    stub.inSecure = (stub.inSecure or 0) + 1
    local ok, a, c = pcall(chunk)
    stub.inSecure = stub.inSecure - 1
    if not ok then error(a, 0) end
    return a, c
end

local Blizz = require("blizzard")
Blizz.Bind(stub)

-- The game's action button template (ActionBarButtonTemplate), built from the
-- game's own code (tests/blizzard/ActionButton.lua): the parts its XML lists,
-- its mixins and scripts in the XML's order, then its OnLoad. Whatever the
-- game's code does on these buttons (a hover, a show, a page change, a drag)
-- really runs here instead of a hand-made copy.
local BUTTON_TEXTURES = { "icon", "IconMask", "SlotBackground", "SlotArt", "Flash", "Border", "NewActionTexture",
                          "SpellHighlightTexture", "LevelLinkLockIcon", "QuickKeybindHighlightTexture" }
local BUTTON_FRAMES = { "AutoCastOverlay", "TextOverlayContainer", "InterruptDisplay", "SpellCastAnimFrame",
                        "TargetReticleAnimFrame" }
-- Parts and flags the game's code only creates when needed (`if not self.X`).
-- They read nil on these buttons rather than as the stub's no-op method.
local BUTTON_LAZY = { ProfessionQualityOverlayFrame = true, TypeIconOverlayFrame = true,
                      AssistedCombatRotationFrame = true, UpdateTooltip = true }
local ButtonMT = { __index = function(t, k)
    if BUTTON_LAZY[k] then return nil end
    return WidgetMT.__index(t, k)
end }
-- ActionButtonTemplate.xml's scripts. A template's own scripts beat inherited ones.
local BUTTON_SCRIPTS = {
    OnEnter = "ActionBarButtonMixin_OnEnter",
    OnLeave = "ActionBarButtonMixin_OnLeave",
    OnDragStart = "ActionBarButtonMixin_OnDragStart",
    OnAttributeChanged = "ActionBarActionButtonDerivedMixin_OnAttributeChanged",
    OnEvent = "ActionBarActionButtonDerivedMixin_OnEvent",
    OnClick = "ActionBarActionButtonDerivedMixin_OnClick",
    OnReceiveDrag = "ActionBarActionButtonDerivedMixin_OnReceiveDrag",
    OnDragStop = "ActionBarActionButtonDerivedMixin_OnDragStop",
    OnShow = "ActionBarActionButtonDerivedMixin_OnShow",
    OnHide = "ActionBarActionButtonDerivedMixin_OnHide",
}
stub.BUTTON_SCRIPTS = BUTTON_SCRIPTS

-- The game's code on an addon's button runs tainted, even when a state driver's
-- secure snippet set it off, because it reads the methods and fields addon code
-- put there. A page change in combat showed this in taint.log.
local function asTainted(fn)
    return function(self, ...)
        if self.__game then return fn(self, ...) end
        local keep = stub.inSecure
        stub.inSecure = 0
        local ok, err = pcall(fn, self, ...)
        stub.inSecure = keep
        if not ok then error(err, 0) end
    end
end

local function actionButton(b, onLoad)
    if not stub.gameButtonsLoaded then
        Blizz.Load("ActionButton.lua")
        Blizz.FillFrames()
        stub.gameButtonsLoaded = true
    end
    setmetatable(b, ButtonMT)
    b.__protected = true
    for _, k in ipairs(BUTTON_TEXTURES) do b[k] = b:CreateTexture() end
    -- The template's red attack flash keeps its atlas size from the top-left corner,
    -- so on a button that isn't square it hangs past the edge.
    b.Flash:SetPoint("TOPLEFT")
    b.Flash:Hide()
    b.Name, b.HotKey, b.Count = b:CreateFontString(), b:CreateFontString(), b:CreateFontString()
    for _, k in ipairs(BUTTON_FRAMES) do b[k] = CreateFrame("Frame", nil, b) end
    function b.AutoCastOverlay:ShowAutoCastEnabled(on) self.__autoCast = on end    -- AutoCastOverlayMixin's
    b.SpellHighlightAnim = b:CreateAnimationGroup()     -- the XML's animation
    for _, k in ipairs({ "cooldown", "chargeCooldown", "lossOfControlCooldown" }) do
        local cd = CreateFrame("Cooldown", nil, b)
        function cd:SetCooldownFromDurationObject(d) self.__duration = d end
        function cd:Clear() self.__duration = nil end
        b[k] = cd
    end
    local tex = {}
    for _, k in ipairs({ "Normal", "Highlight", "Pushed", "Checked" }) do
        tex[k] = b:CreateTexture()
        b["Get" .. k .. "Texture"] = function() return tex[k] end
        b[k .. "Texture"] = tex[k]      -- the XML's parentKeys, which the game's code reads
    end
    -- The XML's size and anchors (Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml):
    -- 45 x 45. The icon (no anchors) and the slot art fill it, the name sits at
    -- the bottom, the hotkey top right, the count bottom right, and the text
    -- layer covers all of it.
    b.__w, b.__h = 45, 45
    for _, k in ipairs({ "icon", "SlotBackground", "SlotArt" }) do b[k].__points = { { "ALL", b } } end
    b.IconMask.__points = { { "CENTER", b.icon, "CENTER", 0, 0 } }
    b.Name.__w, b.Name.__h, b.Name.__points = 36, 10, { { "BOTTOM", b, "BOTTOM", 0, 2 } }
    b.HotKey.__w, b.HotKey.__h, b.HotKey.__points = 32, 10, { { "TOPRIGHT", b, "TOPRIGHT", -5, -5 } }
    b.HotKey.__justifyH, b.Count.__justifyH = "RIGHT", "RIGHT"
    b.Count.__points = { { "BOTTOMRIGHT", b, "BOTTOMRIGHT", -5, 5 } }
    b.TextOverlayContainer.__points = { { "ALL", b } }
    b.AutoCastOverlay.__w, b.AutoCastOverlay.__h = 45, 45
    b.AutoCastOverlay.__points = { { "CENTER", b, "CENTER", 0, 0 } }
    for _, k in ipairs({ "cooldown", "chargeCooldown", "lossOfControlCooldown" }) do b[k].__points = { { "ALL", b } } end
    function b:SetChecked(on) self.__checked = on == true end
    function b:GetChecked() return self.__checked == true end
    function b:SetButtonState(s) self.__state = s end
    function b:GetButtonState() return self.__state or "NORMAL" end
    -- From a game file the tests don't fetch (the ping mixin). It writes a protected
    -- attribute, so a tainted call in combat is blocked.
    function b:UpdatePingAttributes() self:SetAttribute("ping-receiver", nil) end
    -- The client's CalculateAction: the slot from the "action" attribute.
    function b:CalculateAction() return tonumber(self.__attrs.action) or 1 end
    Mixin(b, Blizz.FAKES.QuickKeybindButtonTemplateMixin, Blizz.FAKES.FlyoutButtonMixin, BaseActionButtonMixin,
          ActionBarActionButtonDerivedMixin, ActionBarButtonMixin)
    for script, method in pairs(BUTTON_SCRIPTS) do b:SetScript(script, asTainted(b[method])) end
    asTainted(onLoad or b.ActionBarButtonMixin_OnLoad)(b)
end

-- The game's unit frame ping mixin, line for line (Blizzard_SharedXML/PingableType.lua).
-- The ping system asks the frame under the cursor that has "ping-receiver" for
-- these (Blizzard_PingManager.lua).
local PingableTypeMixin = {
    UpdatePingAttributes = function() end,
    GetIsPingable = function() return true end,
    GetAllowRadialWheel = function() return true end,
    GetTargetInfo = function() return {} end,
}
local PingableType_UnitFrameMixin = {}
for k, v in pairs(PingableTypeMixin) do PingableType_UnitFrameMixin[k] = v end
function PingableType_UnitFrameMixin:GetTargetInfo()
    return { guid = UnitGUID(self.unit or self:GetAttribute("unit")) }
end

-- Templates the client would build. Tests add their own (abworld.lua).
local BASE_TEMPLATES = {
    -- PingAttributes.xml: the mixin plus the XML attribute ping-receiver = true.
    PingableUnitFrameTemplate = function(f)
        for k, v in pairs(PingableType_UnitFrameMixin) do f[k] = v end
        f.__attrs["ping-receiver"] = true
    end,
    ActionBarButtonTemplate = actionButton,
    -- Blizzard_FrameXMLUtil/Mainline/Cooldown.xml: setAllPoints="true", so a new
    -- cooldown already covers its parent; points set after it add to those two.
    CooldownFrameTemplate = function(f)
        local p = f.__parent
        f.__points = { { "TOPLEFT", p, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0 } }
    end,
    SecureHandlerBaseTemplate = function(f) f.__protected = true end,
    -- SecureHandlers.lua: OnClick runs the frame's "_onclick" snippet (self,
    -- button, down), then the client's PostClick runs the addon's script.
    SecureHandlerClickTemplate = function(f)
        f.__protected = true
        f.__scripts.OnClick = function(self, button, down)
            local code = self.__attrs._onclick
            if type(code) == "string" then stub.RunSnippet(self, code, { button = button, down = down == true }) end
        end
    end,
    -- OnMouseWheel runs "_onmousewheel" (self, delta).
    SecureHandlerMouseWheelTemplate = function(f)
        f.__protected = true
        f.__scripts.OnMouseWheel = function(self, delta)
            local code = self.__attrs._onmousewheel
            if type(code) == "string" then stub.RunSnippet(self, code, { delta = delta }) end
        end
    end,
    -- OnShow and OnHide run "_onshow" and "_onhide".
    SecureHandlerShowHideTemplate = function(f)
        f.__protected = true
        for script, attr in pairs({ OnShow = "_onshow", OnHide = "_onhide" }) do
            f.__scripts[script] = function(self)
                local code = self.__attrs[attr]
                if type(code) == "string" then stub.RunSnippet(self, code) end
            end
        end
    end,
    SecureHandlerStateTemplate = function(f)
        f.__protected = true
        function f:SetFrameRef(label, ref) self.__attrs["frameref-" .. label] = ref end
        function f:Execute(code) stub.RunSnippet(self, code) end
    end,
    -- UIPanelTemplates.xml: a frame whose link clicks run the game's own
    -- InlineHyperlinkFrame_OnClick, so SetItemRef runs as the game's code even
    -- on a frame an addon made (stub.gameClick counts it).
    InlineHyperlinkFrameTemplate = function(f)
        f.__links = true
        f.tooltipFrame = _G.GameTooltip
        f.__scripts.OnHyperlinkClick = function(self, link, text, button)
            stub.gameClick = (stub.gameClick or 0) + 1
            local ok, err = pcall(_G.InlineHyperlinkFrame_OnClick, self, link, text, button)
            stub.gameClick = stub.gameClick - 1
            if not ok then error(err, 0) end
        end
    end,
}

-- UIPanelTemplates.lua, line for line (hasIconHyperlinks is never set here).
_G.InlineHyperlinkFrame_OnClick = function(self, link, text, button)
    SetItemRef(link, text, button)
end

-- A community invite ("[Join: Name]", link clubTicket:<id>): the game's link
-- handler (ItemRefHandlersShared.lua) and Blizzard_Communities/CommunitiesHyperlink.lua,
-- line for line. The game makes ONE ticket listener, on the first invite click
-- of the session, and sets its OnEvent then. Made while an addon's code was on
-- the stack, its OnEvent runs tainted for the rest of the session: its
-- C_Club.GetLastTicketResponse (HasRestrictions) is refused with "blocked from an
-- action only available to the Blizzard UI", blamed on that addon, for every
-- later invite too, even one clicked in the game's own chat; the ticket stays
-- pending, so its window never opens. stub.Communities() puts a fresh one in
-- place and returns its record: requested and opened ticket ids, the listener's
-- taint. stub.ClubTicketLink(link, text, button) is the game's handler (route a
-- test's SetItemRef to it); stub.ClubTicketAnswer(id) is the server's reply.
function stub.Communities()
    local club = { requested = {}, opened = {}, taint = nil }
    local pendingTicketIds = {}
    local ticketListener
    local function onEvent(self, event, ticketId)
        if event ~= "CLUB_TICKET_RECEIVED" then return end
        if club.taint then
            stub.errors[#stub.errors + 1] = "ADDON_ACTION_FORBIDDEN: " .. club.taint .. " C_Club.GetLastTicketResponse()"
            return
        end
        if pendingTicketIds[ticketId] then
            -- No error: CommunitiesFrame.CommunitiesList:AddTicket opens the window on the invite.
            club.opened[#club.opened + 1] = ticketId
            pendingTicketIds[ticketId] = nil
            if next(pendingTicketIds) == nil then ticketListener:UnregisterEvent("CLUB_TICKET_RECEIVED") end
        end
    end
    _G.CommunitiesHyperlink = {
        OnClickLink = function(ticketId)
            if not ticketListener then
                ticketListener = CreateFrame("Frame")
                club.taint = stub.AddonOnStack()
                ticketListener:SetScript("OnEvent", onEvent)
            end
            if not pendingTicketIds[ticketId] then
                ticketListener:RegisterEvent("CLUB_TICKET_RECEIVED")
                pendingTicketIds[ticketId] = true
                club.requested[#club.requested + 1] = ticketId -- C_Club.RequestTicket(ticketId)
            end
        end,
    }
    stub.club = club
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function() _G.CommunitiesHyperlink, stub.club = nil, nil end
    return club
end
function stub.ClubTicketLink(link, text, button)
    if IsModifiedClick("CHATLINK") and button == "LeftButton" then
        if ChatFrameUtil.InsertLink(text) then return end
    end
    local ticketId = string.match(link, "^clubTicket:([^:]*)")
    CommunitiesHyperlink.OnClickLink(ticketId)
end
function stub.ClubTicketAnswer(ticketId) stub.FireEvent("CLUB_TICKET_RECEIVED", ticketId) end

-- LinkUtil.lua (Blizzard_SharedXML), line for line: the game's player and
-- Battle.net name links.
_G.LinkUtil = _G.LinkUtil or {}
function LinkUtil.FormatLink(linkType, linkDisplayText, ...)
    local linkFormatTable = { ("|H%s"):format(linkType), ... }
    local returnLink = table.concat(linkFormatTable, ":")
    if linkDisplayText then
        return returnLink .. ("|h%s|h"):format(linkDisplayText)
    else
        return returnLink .. "|h"
    end
end
_G.GetPlayerLink = function(characterName, linkDisplayText, lineID, chatType, chatTarget)
    if lineID or chatType or chatTarget then
        return LinkUtil.FormatLink("player", linkDisplayText, characterName, lineID or 0, chatType or 0, chatTarget or "")
    else
        return LinkUtil.FormatLink("player", linkDisplayText, characterName)
    end
end
_G.GetBNPlayerLink = function(name, linkDisplayText, bnetIDAccount, lineID, chatType, chatTarget)
    return LinkUtil.FormatLink("BNplayer", linkDisplayText, name, bnetIDAccount, lineID or 0, chatType, chatTarget)
end

-- The chat box Enter and the REPLY key open (Blizzard_ChatFrameBase: ChatFrameUtil.lua,
-- ChatFrameEditBox.lua). LAST_ACTIVE_CHAT_EDIT_BOX is a plain global. Written
-- while an addon's code is on the stack (its click ran the game's OpenChat, or it
-- hid a chat window and the box's OnHide picked another), it keeps that addon's
-- taint until the game's own code writes it again. ReplyTell reads it first
-- (ChooseBoxForSend), so GetLastTellTarget then compares the last whisperer's
-- name tainted, and in a battleground that name is a secret.
local function addonOnStack()
    for level = 2, 80 do
        local info = debug.getinfo(level, "S")
        if not info then return nil end
        local src = info.source or ""
        if string.sub(src, 1, 1) == "@" and not string.find(src, "^@%.?/?tests[/\\]") then
            return string.match(src, "(DaylightUI_%a+)") or "DaylightUI"
        end
    end
end
stub.AddonOnStack = addonOnStack
function stub.SetLastActiveWindow(eb)
    _G.LAST_ACTIVE_CHAT_EDIT_BOX = eb
    stub.Mark(nil, "LAST_ACTIVE_CHAT_EDIT_BOX", addonOnStack())
end
-- ChatFrameEditBoxMixin:OnHide: the last active box, hidden with its window,
-- hands over to the dock's selected window's box.
function stub.ChatEditBoxOnHide(eb)
    eb:SetScript("OnHide", function(self)
        if _G.LAST_ACTIVE_CHAT_EDIT_BOX == self and self:IsShown() then
            local sel = FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK)
            stub.SetLastActiveWindow(sel and sel.editBox)
        end
    end)
end
-- ChatFrameUtil.ReplyTell, from the REPLY key: lastTell is the newest whisperer.
function stub.ReplyTell(lastTell)
    local _, by = issecurevariable("LAST_ACTIVE_CHAT_EDIT_BOX")
    if by and isSecret(lastTell) then
        error("Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua:638: attempt to compare local 'value' "
            .. "(a secret string value, while execution tainted by '" .. by .. "')", 0)
    end
    return _G.LAST_ACTIVE_CHAT_EDIT_BOX
end

-- The game's chat box with the controller UI on (Blizzard_ChatFrameBase). Its
-- OnEditFocusGained (ChatFrameEditBox.lua) runs ChatFrameUtil.ActivateChat and
-- chatFrame:SetGamepadFocus = FrameControlsManager:FrameShown(chatFrame)
-- (Mainline FloatingChatFrame.lua); OnEditFocusLost runs FrameHidden. Listed while
-- an addon's code is on the stack, its footer's bindings go on the stack tainted,
-- and taking it off again (Enter sends, Escape cancels) has the game refuse
-- SetPreferredGamepadInteractTarget, blamed on that addon (chat.blocked).
-- chat.Away() is the D-pad going to another window: the frame's UnfocusGamepad
-- clears the box's focus, and it stays the active box. ChatFrameUtil.InsertLink is
-- the Mainline override's chat part: Insert into the active box, then SetFocus.
-- Returns chat; chat.done() puts ChatFrameUtil back.
function stub.GameChat()
    local chat = { blocked = {} }
    local frame = CreateFrame("Frame", nil, UIParent)
    local eb = CreateFrame("EditBox", nil, frame)
    chat.box = eb
    local listedBy
    local function padUI() return _G.InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() end
    local function chatLocked()
        local C = _G.C_ChatInfo
        return stub.chatLocked == true or stub.restrictions[Enum.AddOnRestrictionType.Chat] == true
            or (type(C) == "table" and type(C.InChatMessagingLockdown) == "function" and C.InChatMessagingLockdown() == true)
    end
    -- A line an addon wrote in keeps that addon's taint until the box is cleared:
    -- in a chat lockdown the game's own SendChatMessage (HasRestrictions) is then
    -- refused on Enter, "UNKNOWN()" blamed on the addon (players' errors, in a
    -- battleground and in a dungeon). chat.Type is the player's typing, chat.sent
    -- the lines that went out.
    local setText, wroteBy = eb.SetText, nil
    eb.SetText = function(self, text) wroteBy = addonOnStack(); return setText(self, text) end
    eb.Insert = function(self, text)
        wroteBy = wroteBy or addonOnStack()
        setText(self, (self:GetText() or "") .. text)
    end
    -- In a chat lockdown the chat box's HasFocus answers a secret boolean (seen in
    -- a player's error in Alterac Valley).
    eb.HasFocus = function(self)
        local f = stub.focus == self
        if chatLocked() then return stub.Secret(f) end
        return f
    end
    eb:SetScript("OnEditFocusGained", function(self)
        _G.ACTIVE_CHAT_EDIT_BOX = self
        stub.SetLastActiveWindow(self)
        self:Show()
        if padUI() then listedBy = addonOnStack() or false end
    end)
    eb:SetScript("OnEditFocusLost", function()
        if padUI() and listedBy then
            chat.blocked[#chat.blocked + 1] = listedBy
            stub.FireEvent("ADDON_ACTION_FORBIDDEN", listedBy, "SetPreferredGamepadInteractTarget()")
        end
        listedBy = nil
    end)
    local was = _G.ChatFrameUtil
    _G.ChatFrameUtil = {
        GetActiveWindow = function() return _G.ACTIVE_CHAT_EDIT_BOX end,
        InsertLink = function(text)
            if not text then return false end
            local active = _G.ACTIVE_CHAT_EDIT_BOX
            if active then
                active:Insert(text)
                active:SetFocus()
                return true
            end
            return false
        end,
    }
    function chat.Open() eb:Show(); eb:SetFocus() end
    function chat.Away() eb:ClearFocus() end
    chat.sent = {}
    function chat.Type(text) setText(eb, (eb:GetText() or "") .. text) end
    function chat.Enter()
        local text = eb:GetText() or ""
        if wroteBy and text ~= "" and chatLocked() then
            chat.blocked[#chat.blocked + 1] = wroteBy
            stub.FireEvent("ADDON_ACTION_BLOCKED", wroteBy, "UNKNOWN()")
        elseif text ~= "" then
            chat.sent[#chat.sent + 1] = text
        end
        eb:ClearFocus(); eb:SetText(""); eb:Hide(); _G.ACTIVE_CHAT_EDIT_BOX = nil
    end
    function chat.done() _G.ChatFrameUtil, _G.ACTIVE_CHAT_EDIT_BOX = was, nil end
    return chat
end

-- Key bindings: stub.bindings[command] = { key, ... }. Override bindings are kept
-- by key in stub.overrides and are protected in combat, like the client.
_G.GetBindingKey = function(cmd)
    local keys = stub.bindings[cmd]
    if keys then return unpack(keys) end
end
-- The command bound to a key ("BUTTON4", "SHIFT-BUTTON4"), or "" when none.
_G.GetBindingAction = function(key)
    for cmd, keys in pairs(stub.bindings) do
        for _, k in ipairs(keys) do if k == key then return cmd end end
    end
    return ""
end
_G.GetBindingText = function(key) return key end
_G.GetCurrentBindingSet = function() return 1 end
-- The client's: a key belongs to one command at a time, a command keeps its keys
-- in the order they were bound (the game's KeybindListener relies on that), and
-- nil unbinds the key. Refused in combat. Nothing lasts until SaveBindings;
-- LoadBindings takes the last saved set back (Quick Keybind's Cancel).
_G.SetBinding = function(key, cmd)
    blockedInCombat("SetBinding")
    for c, keys in pairs(stub.bindings) do
        for i = #keys, 1, -1 do if keys[i] == key then table.remove(keys, i) end end
        if #keys == 0 then stub.bindings[c] = nil end
    end
    if cmd then
        stub.bindings[cmd] = stub.bindings[cmd] or {}
        table.insert(stub.bindings[cmd], key)
    end
    return true
end
local function copyBindings(from)
    local out = {}
    for c, keys in pairs(from or {}) do out[c] = { unpack(keys) } end
    return out
end
_G.SaveBindings = function() stub.savedBindings = copyBindings(stub.bindings) end
_G.LoadBindings = function() stub.bindings = copyBindings(stub.savedBindings or stub.bindings) end
_G.IsMetaKeyDown = function() return stub.meta == true end
-- From the game's Blizzard_SharedXML/BindingUtil.lua, line for line.
do
    local metaKeys = { LALT = 1, RALT = 2, LCTRL = 3, RCTRL = 4, LSHIFT = 5, RSHIFT = 6, LMETA = 7, RMETA = 8,
                       ALT = 9, CTRL = 10, SHIFT = 11, META = 12 }
    local ignoredKeys = { UNKNOWN = true, BUTTON1 = true, BUTTON2 = true }
    local mouse = { LeftButton = "BUTTON1", RightButton = "BUTTON2", MiddleButton = "BUTTON3" }
    for i = 1, 31 do mouse["Button" .. i] = "BUTTON" .. i end
    _G.GetConvertedKeyOrButton = function(k) return mouse[k] or k end
    _G.IsMetaKey = function(k) return metaKeys[k] ~= nil end
    _G.IsKeyPressIgnoredForBinding = function(k) return IsMetaKey(k) or ignoredKeys[k] == true end
    _G.CreateKeyChordStringUsingMetaKeyState = function(key)
        local chord = {}
        if IsAltKeyDown() then table.insert(chord, "ALT") end
        if IsControlKeyDown() then table.insert(chord, "CTRL") end
        if IsShiftKeyDown() then table.insert(chord, "SHIFT") end
        if IsMetaKeyDown() then table.insert(chord, "META") end
        if not IsMetaKey(key) then table.insert(chord, key) end
        return table.concat(chord, "-")
    end
    _G.GetBindingName = function(binding) return _G["BINDING_NAME_" .. tostring(binding)] or binding end
end
-- The game's own Settings rows set these (ModifiedClickSettingMixin).
stub.modifiedClicks = {}
_G.GetModifiedClick = function(action) return stub.modifiedClicks[action] or "NONE" end
_G.SetModifiedClick = function(action, key) stub.modifiedClicks[action] = key end
_G.SetOverrideBindingClick = function(owner, _, key, name, button)
    blockedInCombat("SetOverrideBindingClick")
    stub.overrides[key] = { owner = owner, click = name, button = button }
end
_G.SetOverrideBinding = function(owner, _, key, cmd)
    blockedInCombat("SetOverrideBinding")
    if cmd == nil then   -- nil clears this owner's binding on the key
        local o = stub.overrides[key]
        if o and o.owner == owner then stub.overrides[key] = nil end
        return
    end
    stub.overrides[key] = { owner = owner, command = cmd }
end
-- A key press by the player. Its override binding goes first, as in the client
-- (a click binding clicks the named button as a hardware event, with its secure
-- part untainted). Otherwise the command's own function from stub.commands runs.
-- A key pressed and let go. A button bound to it that takes both its down and
-- up clicks ("AnyDown", "AnyUp") gets both, as the game sends them.
local function bothWays(b)
    local down, up = false, false
    for _, t in ipairs(b.__clickTypes or {}) do
        if t == "AnyDown" then down = true elseif t == "AnyUp" then up = true end
    end
    return down and up
end
function stub.KeyClick(b, button, down)
    stub.hardware = (stub.hardware or 0) + 1
    for _, name in ipairs({ "PreClick", "OnClick", "PostClick" }) do
        local fn = b.__scripts[name]
        if fn then
            local ok, err = pcall(fn, b, button or "LeftButton", down)
            if not ok then stub.hardware = stub.hardware - 1; error(err, 0) end
        end
    end
    stub.hardware = stub.hardware - 1
end
-- Only the press, or only the release, of a key with a button bound to it.
function stub.KeyDown(key)
    local o = assert(stub.overrides[key] and stub.overrides[key].click, "nothing clicked by " .. key)
    stub.KeyClick(_G[o], stub.overrides[key].button, true)
end
function stub.KeyUp(key)
    local o = assert(stub.overrides[key] and stub.overrides[key].click, "nothing clicked by " .. key)
    stub.KeyClick(_G[o], stub.overrides[key].button, false)
end
function stub.PressKey(key)
    local o = stub.overrides[key]
    if o and o.click then
        local b = _G[o.click]
        assert(type(b) == "table", "no button " .. tostring(o.click))
        if bothWays(b) and not b.__protected then
            stub.KeyClick(b, o.button, true)
            -- The release goes to what the key is bound to by then.
            local now = stub.overrides[key]
            local after = now and now.click and _G[now.click]
            if after and after == b then stub.KeyClick(b, o.button, false) end
            return
        end
        b:Click(o.button or "LeftButton")
        return
    end
    local cmd = (o and o.command) or GetBindingAction(key)
    local fn = stub.commands and stub.commands[cmd]
    if fn then stub.Key(fn) end
end
-- A notch of the wheel with the mouse over a frame. The nearest frame from there
-- up that takes the wheel keeps it, whether or not its script does anything with
-- it, and only a wheel nobody took runs its key binding.
function stub.WheelOver(frame, delta)
    while frame do
        if frame:IsMouseWheelEnabled() then
            local fn = frame:GetScript("OnMouseWheel")
            if fn then fn(frame, delta) end
            return
        end
        frame = frame:GetParent()
    end
    stub.PressKey(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
end
_G.ClearOverrideBindings = function(owner)
    blockedInCombat("ClearOverrideBindings")
    for k, v in pairs(stub.overrides) do if v.owner == owner then stub.overrides[k] = nil end end
end
_G.IsKeyDown = function(k) return stub.keysDown[k] == true end
-- The game's unit watch is an attribute on its protected manager
-- (SecureStateDriver.lua), so it's blocked in combat like any protected change.
-- With asState the manager only sets "state-unitexists" (true/false, only on a
-- change) instead of showing and hiding the frame. Registering runs one check at
-- once, as the game does; stub.UnitWatch() stands in for the manager's later
-- checks (every 0.2 s and on unit events).
stub.unitWatchers = setmetatable({}, { __mode = "k" })
function stub.RunUnitWatch(f)
    local unit = f:GetAttribute("unit")
    local exists = type(unit) == "string" and (UnitExists(unit) or UnitIsVisible(unit)) and true or false
    stub.inSecure = (stub.inSecure or 0) + 1
    local ok, err = pcall(function()
        if f.__unitWatch == "state" then
            if f:GetAttribute("state-unitexists") ~= exists then f:SetAttribute("state-unitexists", exists) end
        elseif exists then
            f:Show(); f:SetAttribute("statehidden", nil)
        else
            f:Hide(); f:SetAttribute("statehidden", true)
        end
    end)
    stub.inSecure = stub.inSecure - 1
    if not ok then error(err, 0) end
end
function stub.UnitWatch()
    for f in pairs(stub.unitWatchers) do
        if f.__unitWatch then stub.RunUnitWatch(f) end
    end
end
_G.RegisterUnitWatch = function(f, asState)
    blockedInCombat("RegisterUnitWatch")
    f.__unitWatch = asState and "state" or true
    stub.unitWatchers[f] = true
    if asState then stub.RunUnitWatch(f) end
end
_G.UnregisterUnitWatch = function(f) blockedInCombat("UnregisterUnitWatch"); f.__unitWatch = false end
-- From SecureHandlers.lua: a frame ref for a header's snippets, and running a
-- snippet on a header now. Both are protected changes, so out of combat only.
_G.SecureHandlerSetFrameRef = function(frame, label, ref)
    blockedInCombat("SecureHandlerSetFrameRef")
    assert(type(frame) == "table" and frame.__protected, "SecureHandlerSetFrameRef: a secure header")
    frame.__attrs["frameref-" .. label] = ref
end
_G.SecureHandlerExecute = function(frame, body)
    blockedInCombat("SecureHandlerExecute")
    assert(type(frame) == "table" and frame.__protected, "SecureHandlerExecute: a secure header")
    stub.RunSnippet(frame, body)
end
-- SecureHandlers.lua: a header's snippet runs before the frame's own script, in
-- the restricted environment (self is a handle). OnAttributeChanged skips names
-- starting with "_" (Wrapped_Attribute). Wrapping is a protected change.
-- OnClick's third body runs after the click (stub.SecureClick), and only when the
-- first returned a second value, its message.
_G.SecureHandlerWrapScript = function(frame, script, header, preBody, postBody)
    blockedInCombat("SecureHandlerWrapScript")
    assert(type(header) == "table" and header.__protected, "SecureHandlerWrapScript: a secure header")
    local old = frame.__scripts[script]
    if script == "OnClick" and type(preBody) == "string" then
        frame.__wrappedClick = frame.__wrappedClick or {}
        local message
        table.insert(frame.__wrappedClick, 1, function(self, button, down)
            message = nil
            if not stub.combat or self.__protected then
                local new, m = stub.RunSnippet(self, preBody, { owner = handle(header), button = button, down = down })
                message = m
                return new
            end
        end)
        if type(postBody) == "string" then
            frame.__wrappedAfter = frame.__wrappedAfter or {}
            table.insert(frame.__wrappedAfter, function(self, button, down)
                if message == nil then return end
                stub.RunSnippet(self, postBody, { owner = handle(header), message = message, button = button, down = down })
            end)
        end
    end
    noteUpdater(frame, script)
    frame.__scripts[script] = function(self, ...)
        -- Wrapped_Drag: false stops there, "action" and a slot picks that slot up
        -- (or puts down what's on the mouse) from the game's own code.
        if script == "OnDragStart" or script == "OnReceiveDrag" then
            if stub.combat and not self.__protected then return end
            local kind, target = stub.RunSnippet(self, preBody, { owner = handle(header), button = (...) })
            if kind == false then return end
            if kind == "action" then
                stub.inSecure = (stub.inSecure or 0) + 1
                local ok, err = pcall(PickupAction, target)
                stub.inSecure = stub.inSecure - 1
                if not ok then error(err, 0) end
                return
            end
        elseif script == "OnAttributeChanged" then
            local name, value = ...
            if type(preBody) == "string" and not tostring(name):match("^_") then
                stub.RunSnippet(self, preBody, { name = name, value = value })
            end
        elseif script == "OnClick" then
            -- Wrapped_Click: the snippet gets self, button, down and owner (the
            -- header's handle), only while out of combat or on a protected frame.
            local button, down = ...
            if type(preBody) == "string" and not self.__wrapsRan and (not stub.combat or self.__protected) then
                stub.RunSnippet(self, preBody, { owner = handle(header), button = button, down = down })
            end
        elseif type(preBody) == "string" then
            stub.RunSnippet(self, preBody)
        end
        if old then return old(self, ...) end
    end
end
_G.C_AddOns = {
    -- An addon's .toc fields (stub.addonMeta[addon][field], e.g. a plugin's Title
    -- or Author). "test" for anything else.
    GetAddOnMetadata = function(n, f)
        local m = stub.addonMeta[n]
        if m then return m[f] end
        return "test"
    end,
    IsAddOnLoaded = function(n) return stub.loadedAddOns[n] == true end,
    -- Loads one of Daylight UI's own load-on-demand addons from its .toc, at
    -- once, then fires its ADDON_LOADED, as the client does. Switched off in
    -- the AddOns list (for this character or every one) it gives false and
    -- "DISABLED"; with no .toc here, false and "MISSING". Loaded already: true.
    LoadAddOn = function(n)
        if stub.loadedAddOns[n] then return true end
        local s = stub.addonState[n]
        if s then
            local on = s[UnitGUID("player")]
            if on == nil then on = s["*"] end
            if on == false then return false, "DISABLED" end
        end
        local files = stub.TocFiles(n)
        if not files then return false, "MISSING" end
        local here = GetLocale and GetLocale() or "enUS"
        local list = {}
        for _, f in ipairs(files) do
            if not f.locales or f.locales[here] then list[#list + 1] = f.path end
        end
        stub.LoadFiles("", list, n, {})
        stub.loadedAddOns[n] = true
        stub.FireEvent("ADDON_LOADED", n)
        return true
    end,
    DoesAddOnExist = function(n) return stub.installedAddOns[n] == true end,
    -- Switched on or off by name for one character ("*" for every character), as
    -- the AddOns list keeps it; otherwise on when loaded. The character is its
    -- GUID: the game's own AddOns list passes GetAddonCharacter(), which is
    -- UnitGUID("player"), and nothing else.
    -- A character's name matches no character. Switching by name changed nothing
    -- for a player (keeping Baganator left Daylight UI's bags on), so here it
    -- changes nothing and reads every character's state. That part is a guess
    -- from the report.
    EnableAddOn = function(n, who)
        if who ~= nil and who ~= UnitGUID("player") then return end
        stub.addonState[n] = stub.addonState[n] or {}
        stub.addonState[n][who or "*"] = true
    end,
    DisableAddOn = function(n, who)
        if who ~= nil and who ~= UnitGUID("player") then return end
        stub.addonState[n] = stub.addonState[n] or {}
        stub.addonState[n][who or "*"] = false
    end,
    GetAddOnEnableState = function(n, who)
        if who ~= nil and who ~= UnitGUID("player") then who = nil end
        local s = stub.addonState[n]
        local on = s and s[who or "*"]
        if on == nil and s then on = s["*"] end
        if on == nil then on = stub.loadedAddOns[n] == true end
        return on and 2 or 0
    end,
}
-- Refuses a secret unit, as the game's docs say. The third argument leaves
-- the round mask off (a square face).
-- __portraitWho is whose face it now shows (the unit's GUID at the time).
_G.SetPortraitTexture = function(tex, unit, square)
    if issecretvalue and issecretvalue(unit) then error("SetPortraitTexture: secret argument") end
    tex.__portraitUnit, tex.__portraitSquare = unit, square == true
    tex.__portraitWho = UnitGUID(unit)
    stub.portraitTextures = stub.portraitTextures or setmetatable({}, { __mode = "k" })
    stub.portraitTextures[tex] = true
end
-- The client redraws its portrait images and sends PORTRAITS_UPDATED so every
-- face gets drawn again (the game's unit frames, inspect window and character
-- button all do). A texture that isn't drawn again keeps showing whatever the
-- client left behind it: players saw the focus's or their own face on the
-- target. stub.PortraitsReused(guid) puts that face on every drawn texture;
-- the test then fires PORTRAITS_UPDATED itself.
function stub.PortraitsReused(guid)
    for tex in pairs(stub.portraitTextures or {}) do tex.__portraitWho = guid end
end
_G.UnitIsUnit = function(a, b)
    local x, y = U(a), U(b)
    return a == b or (x ~= nil and x == y)
end
_G.UnitInParty = function(u) local x = U(u); return x ~= nil and x.party == true end
_G.UnitInRaid = function(u) local x = U(u); if x and x.raid then return 1 end return nil end
-- A party member the game plays (a delve companion, a follower dungeon's).
_G.UnitInPartyIsAI = function(u) local x = U(u); return x ~= nil and x.ai == true end
_G.UnitIsFriend = function(_, u) local x = U(u); if x then return x.friend == true end return false end
-- Within the game's sight range. A unit's visible = false says it isn't.
_G.UnitIsVisible = function(u)
    local x = U(u)
    if x then return x.visible ~= false end
    return u == "player"
end
-- Lost max health, 0 to 1 (a unit's maxLost), another phase (phaseReason, an
-- Enum.PhaseReason) and another group of this instance (otherParty). The distance
-- is only known for your group: a unit's yards, 20 left out.
_G.GetUnitTotalModifiedMaxHealthPercent = function(u) local x = U(u); return x and x.maxLost or 0 end
_G.UnitPhaseReason = function(u) local x = U(u); return x and x.phaseReason or nil end
_G.UnitInOtherParty = function(u) local x = U(u); return x ~= nil and x.otherParty == true end
_G.UnitDistanceSquared = function(u) local x = U(u); if not x then return 0, false end local d = x.yards or 20; return d * d, true end
_G.PartyUtil = _G.PartyUtil or {}
_G.PartyUtil.GetPhasedReasonString = function(reason) return reason and "This player is in a different phase." or nil end
_G.PARTY_IN_PUBLIC_GROUP_MESSAGE = "This player is in another group in this instance."
_G.UnitInRange = function(u)
    local x = U(u)
    if x and x.inRange ~= nil then return x.inRange, true end
    return false, false
end
-- Spells the player knows (stub.knownSpells[id] = true) and each unit's answer
-- to a spell's range check: x.spellRange (true/false/secret), or a table of
-- answers by spell id. nil means the check is invalid, which is what the game
-- answers for strangers and enemies.
stub.knownSpells = {}
-- Totem slots: stub.totems[slot] = { spell = id, duration = object } while a totem
-- stands. Like the client, GetTotemDuration gives the object while one stands and
-- nothing once the slot empties (never secret), and GetTotemInfo reports an emptied
-- slot as having a totem (spell 0) and gives its spell as a secret in a fight.
stub.totems = {}
_G.GetTotemDuration = function(slot)
    local t = stub.totems[slot]
    return t and t.duration or nil
end
_G.GetTotemInfo = function(slot)
    local t = stub.totems[slot]
    local spell = t and t.spell or 0
    if stub.combat then spell = stub.Secret(spell) end
    return true, "", 0, 0, 0, 1, spell
end
_G.C_SpellBook = _G.C_SpellBook or {}
-- stub.knownPetSpells[id] = true: known in the pet's spellbook (bank 1) only, as
-- the client answers for your pet's own spells.
stub.knownPetSpells = {}
C_SpellBook.IsSpellKnown = function(id, bank)
    if bank == 1 then return stub.knownPetSpells[id] == true end
    return stub.knownSpells[id] == true
end
_G.C_Spell = _G.C_Spell or {}
-- stub.spells[id] = { name, desc } is what C_Spell says about a spell.
C_Spell.GetSpellDescription = function(id) local s = stub.spells and stub.spells[id]; return s and s.desc or "" end
-- stub.spells[id].rank is the game's rank text ("Rank 3"), nil for a spell with no ranks.
C_Spell.GetSpellSubtext = function(id) local s = stub.spells and stub.spells[id]; return s and s.rank end
C_Spell.PickupSpell = function(id) stub.cursor = { "spell", id } end
-- What the game says about a spell; by name it answers with the spell of that
-- name in your spellbook. Some test worlds put a fuller one in.
C_Spell.GetSpellInfo = function(id)
    if type(id) == "string" then
        for sid, sp in pairs(stub.spells or {}) do
            if sp.name == id and stub.knownSpells[sid] then return { name = id, castTime = 0, spellID = sid } end
        end
        return nil
    end
    local s = stub.spells and stub.spells[id]
    if s == nil and not stub.knownSpells[id] then return nil end
    return { name = s and s.name or tostring(id), castTime = 0, spellID = id }
end
-- Attacks that go off on your next swing (Heroic Strike, Raptor Strike, Maul,
-- Cleave) answer true at any distance, seen in game.
stub.NEXT_SWING = { [78] = true, [2973] = true, [6807] = true, [845] = true }
C_Spell.IsSpellInRange = function(id, u)
    local x = U(u)
    if not stub.knownSpells[id] or not x then return nil end
    if stub.NEXT_SWING[id] then return true end
    local r = x.spellRange
    if type(r) == "table" and not isSecret(r) then return r[id] end
    return r
end
-- The game refuses a missing unit here (unit isn't optional in its docs), as
-- a group tile does the moment the header takes its member away.
local function needUnit(u, name, usage)
    if u == nil then error("bad argument #1 to '" .. name .. "' (Usage: " .. usage .. ")", 3) end
end
_G.UnitIsPVP = function(u)
    needUnit(u, "UnitIsPVP", "local result = UnitIsPVP(unit)")
    local x = U(u); return x ~= nil and x.pvp == true
end
_G.UnitFactionGroup = function(u) local x = U(u); if x then return x.faction end end
_G.UnitIsGroupLeader = function(u)
    needUnit(u, "UnitIsGroupLeader", "local isLeader = UnitIsGroupLeader(unit [, partyCategory])")
    local x = U(u)
    if x and isSecret(x.leader) then return x.leader end
    return x ~= nil and x.leader == true
end
_G.UnitLevel = function(u) local x = U(u); return x and x.level end
-- The game always has these; a level 1 character with no XP yet. Tests that
-- care set their own (tests/panelworld.lua).
_G.UnitXP = function() return 0 end
_G.UnitXPMax = function() return 400 end
_G.GetXPExhaustion = function() return nil end
_G.UnitGroupRolesAssigned = function(u) local x = U(u); return (x and x.role) or "NONE" end
-- Texture coords for each role's circle on the client's own sheet. The numbers
-- don't matter here, only that a known role returns some.
local ROLE_COORDS = { TANK = { 0, 0.25, 0, 0.25 }, HEALER = { 0.25, 0.5, 0, 0.25 }, DAMAGE = { 0.5, 0.75, 0, 0.25 } }
_G.GetTexCoordsForRoleSmallCircle = function(role) return unpack(ROLE_COORDS[role] or ROLE_COORDS.DAMAGE) end
_G.IsResting = function() return stub.resting == true end
-- Travelling: stub.flying, stub.taxi (a flight path), stub.vehicle (UnitInVehicle).
_G.IsFlying = function() return stub.flying == true end
_G.UnitOnTaxi = function(u) return u == "player" and stub.taxi == true end
_G.UnitInVehicle = function(u) return u == "player" and stub.vehicle == true end
-- A vehicle with a unit frame of its own (stub.vehicleFrame), and one that hides
-- the pet frame (stub.vehicleHidesPet): what the game's PlayerFrame.lua asks.
_G.UnitHasVehiclePlayerFrameUI = function(u) return u == "player" and stub.vehicleFrame == true end
_G.UnitInVehicleHidesPetFrame = function(u) return u == "player" and stub.vehicleHidesPet == true end
_G.IsInGroup = function() return stub.inGroup == true end
_G.UnitIsGroupAssistant = function(u)
    needUnit(u, "UnitIsGroupAssistant", "local isAssistant = UnitIsGroupAssistant(unit)")
    local x = U(u)
    if x and isSecret(x.assist) then return x.assist end
    return x ~= nil and x.assist == true
end
_G.IsEveryoneAssistant = function() return stub.everyoneAssist == true end
-- A ready check answer: a unit's own ready = "ready" | "notready" | "waiting".
_G.GetReadyCheckStatus = function(u) local x = U(u); return x and x.ready end
-- A summon on its way: a unit's own summon = "Pending" | "Accepted" | "Declined"
-- (Enum.SummonStatus names). Both calls refuse a secret or missing unit token,
-- as in game.
_G.Enum.SummonStatus = { None = 0, Pending = 1, Accepted = 2, Declined = 3 }
_G.C_IncomingSummon = {
    HasIncomingSummon = function(u)
        assert(not isSecret(u), "HasIncomingSummon: secret unit")
        needUnit(u, "HasIncomingSummon", "local hasIncoming = C_IncomingSummon.HasIncomingSummon(unit)")
        local x = U(u)
        return x ~= nil and type(x.summon) == "string"
    end,
    IncomingSummonStatus = function(u)
        assert(not isSecret(u), "IncomingSummonStatus: secret unit")
        needUnit(u, "IncomingSummonStatus", "local status = C_IncomingSummon.IncomingSummonStatus(unit)")
        local x = U(u)
        return Enum.SummonStatus[x and x.summon or "None"] or 0
    end,
}
-- A rez being cast on a unit: its own rez = true. Only the cast shows: it
-- drops back to false the moment the rez lands, as in game.
_G.UnitHasIncomingResurrection = function(u)
    assert(not isSecret(u), "UnitHasIncomingResurrection: secret unit")
    local x = U(u)
    return x ~= nil and x.rez == true
end
_G.HasLFGRestrictions = function() return stub.lfgGroup == true end
_G.UnitInBattleground = function(u) if u == "player" and stub.inBattleground then return 1 end end
-- Group calls the game marks HasRestrictions do nothing for addon code in a fight
-- or in chat lockdown (Blizzard's 12.0.5 API notes), not on a restricted map
-- alone. Each call that ran is logged in
-- stub.groupCalls as "Name(args)".
stub.groupCalls = {}
local function groupCall(name, run)
    return function(...)
        if stub.combat or stub.chatLocked or stub.restrictions[Enum.AddOnRestrictionType.Chat] then
            stub.errors[#stub.errors + 1] = "ADDON_ACTION_BLOCKED: " .. name
            return false
        end
        local args = {}
        for i = 1, select("#", ...) do args[i] = tostring((select(i, ...))) end
        stub.groupCalls[#stub.groupCalls + 1] = name .. "(" .. table.concat(args, ",") .. ")"
        if run then run(...) end
        return true
    end
end
_G.C_PartyInfo = _G.C_PartyInfo or {}
C_PartyInfo.DoReadyCheck = groupCall("DoReadyCheck")
C_PartyInfo.DoCountdown = groupCall("DoCountdown")
C_PartyInfo.SetEveryoneIsAssistant = groupCall("SetEveryoneIsAssistant", function(on) stub.everyoneAssist = on == true end)
_G.InitiateRolePoll = groupCall("InitiateRolePoll")
_G.IsMounted = function() return stub.mounted == true end
-- The camera distance in yards (GetCameraZoom, undocumented but in the game's C
-- API), the player's race and shapeshift form (nil = none). Tests set
-- stub.cameraZoom, stub.race and stub.formID.
_G.GetCameraZoom = function() return stub.cameraZoom or 15 end
-- Any unit's race, as the client: a unit's race = "Night Elf" (players only).
_G.UnitRace = function(u)
    if u ~= "player" then
        local x = U(u)
        if not (x and x.race) then return nil end
        return x.race, x.race, 1
    end
    local race = stub.race or "Human"
    return race, race, 1
end
_G.GetShapeshiftFormID = function() return stub.formID end
-- The camera's own calls. The zoom keys and mouse wheel run MoveViewIn/OutStart
-- (Blizzard_FrameXML/Bindings_Camelot.xml).
for _, n in ipairs({ "CameraZoomIn", "CameraZoomOut", "MoveViewInStart", "MoveViewOutStart", "SetView", "ResetView" }) do
    _G[n] = function() end
end
-- How hard a unit is, both of the game's ways (DifficultyUtil.lua and TargetFrame.lua).
-- The target frame asks the server (C_PlayerInfo.GetContentDifficultyCreatureForPlayer,
-- Enum.RelativeContentDifficulty 0 trivial .. 4 impossible) and paints
-- GetDifficultyColor of the answer. Here the server answers a unit's `.difficulty`,
-- else classic's con colors by level: red 5 over you, orange 3, yellow 2 under,
-- grey past classic's grey level. That last part is a guess at the server, which
-- showed green for a level 36 mob to a level 42 player.
-- GetCreatureDifficultyColor(level) uses retail's level math: grey past
-- UnitQuestTrivialLevelRange (stub.trivialRange, 5, where that 36 went grey).
_G.QuestDifficultyColors = {
    trivial = { r = 0.5, g = 0.5, b = 0.5 }, standard = { r = 0.25, g = 0.75, b = 0.25 },
    difficult = { r = 1, g = 0.82, b = 0 }, verydifficult = { r = 1, g = 0.5, b = 0.25 },
    impossible = { r = 1, g = 0.1, b = 0.1 },
}
stub.trivialRange = 5
local DIFFICULTY_KEYS = { [0] = "trivial", "standard", "difficult", "verydifficult", "impossible" }
_G.GetDifficultyColor = function(d) return QuestDifficultyColors[DIFFICULTY_KEYS[d] or "difficult"] end
_G.UnitQuestTrivialLevelRange = function() return stub.trivialRange end
local function playerLevel() return UnitLevel("player") or 60 end
_G.GetCreatureDifficultyColor = function(level)
    local diff = level - playerLevel()
    if diff >= 5 then return QuestDifficultyColors.impossible end
    if diff >= 3 then return QuestDifficultyColors.verydifficult end
    if diff >= -4 then return QuestDifficultyColors.difficult end
    if -diff <= stub.trivialRange then return QuestDifficultyColors.standard end
    return QuestDifficultyColors.trivial
end
local function classicGrey(p)
    if p <= 5 then return 0 elseif p <= 39 then return p - math.floor(p / 10) - 5 end
    return p - math.floor(p / 5) - 1
end
_G.C_PlayerInfo = _G.C_PlayerInfo or {}
C_PlayerInfo.GetContentDifficultyCreatureForPlayer = function(unit)
    if issecretvalue and issecretvalue(unit) then error("bad argument: secret unit token", 2) end
    local x = U(unit)
    if x and x.difficulty then return x.difficulty end
    local level, p = UnitLevel(unit), playerLevel()
    if type(level) ~= "number" or level < 1 then return 4 end
    local diff = level - p
    if diff >= 5 then return 4 elseif diff >= 3 then return 3 elseif diff >= -2 then return 2 end
    if level > classicGrey(p) then return 1 end
    return 0
end
_G.UnitAffectingCombat = function(u) local x = U(u); return x ~= nil and x.combat == true end
-- Threat. A mob's list: stub.units[mob].threatList = { [unit] = { status,
-- scaled, raw, value } } (tanking is status 2 or 3). Without a list, the short
-- form applies: the mob's own .threat is your status on it, and a unit's .threat
-- with no mob is its highest on anything.
local function threatEntry(u, mob)
    local m = U(mob)
    return m and type(m.threatList) == "table" and m.threatList[u] or nil
end
_G.UnitIsAFK = function(u) local x = U(u); return x ~= nil and x.afk == true end   -- secret in chat lockdown, per the docs
_G.UnitIsDND = function(u) local x = U(u); return x ~= nil and x.dnd == true end   -- same
-- The raid roster by index, as the client's: name, rank, subgroup, level, class
-- name, class token, zone, online, dead, duty ("MAINTANK"/"MAINASSIST" from the
-- unit's .duty), master looter, combat role (the unit's .role).
_G.GetRaidRosterInfo = function(i)
    local x = U("raid" .. tostring(i))
    if not x then return nil end
    return x.name, 0, x.subgroup or 1, x.level, x.class, x.class, nil, true, x.dead == true, x.duty, false, x.role or "NONE"
end
-- name, rank name, rank index, as the client's.
_G.GetGuildInfo = function(u) local x = U(u); if x then return x.guild, x.guildRank, x.guildRank and 1 or nil end end
_G.UnitThreatSituation = function(u, mob)
    needUnit(u, "UnitThreatSituation", "local result = UnitThreatSituation(unit [, mobGUID])")
    local x = U(u)
    if not mob then return x and x.threat end
    local e = threatEntry(u, mob)
    if e then return e.status end
    local m = U(mob)
    if m and u == "player" then return m.threat end
end
_G.UnitDetailedThreatSituation = function(u, mob)
    local e = threatEntry(u, mob)
    if e then return e.status >= 2, e.status, e.scaled, e.raw, e.value end
    local x = U(mob)
    if x and x.threat ~= nil and (u == "player" or not x.threatList) then return x.threat >= 2, x.threat end
end
_G.C_Secrets = _G.C_Secrets or {}
C_Secrets.ShouldUnitThreatValuesBeSecret = function(u, mob) return stub.ThreatSecret("threatValues", u, mob) end
C_Secrets.ShouldUnitThreatStateBeSecret = function(u, mob) return stub.ThreatSecret("threatState", u, mob) end
_G.UnitGetIncomingHeals = function(u) local x = U(u); return x and x.incoming end
_G.UnitGetTotalAbsorbs = function(u) local x = U(u); return x and x.absorbs end

-- The client's heal prediction calculator (UnitHealPredictionCalculator*Documentation),
-- switched on per test with stub.HealCalc() until the next stub.Load. A unit's
-- amounts come from stub.units[u]: incoming (all heals), incomingMine (the
-- player's), absorbs, healAbsorbs, health, maxHealth. Clamped as the docs say.
-- Under a restriction every amount and flag comes back secret. Returns the
-- calculators made (each keeps its modes) and lastHealer. opts.healAbsorbMode:
-- the mode a new calculator starts in (the docs don't say; 0 here).
stub.HEAL_CALC_ENUMS = {
    UnitDamageAbsorbClampMode = { MissingHealth = 0, MissingHealthWithoutIncomingHeals = 1, MaximumHealth = 2 },
    UnitHealAbsorbClampMode = { CurrentHealth = 0, MaximumHealth = 1 },
    UnitHealAbsorbMode = { ReducedByIncomingHeals = 0, Total = 1 },
    UnitIncomingHealClampMode = { MissingHealth = 0, MaximumHealth = 1 },
}
local function calcOut(v)
    if stub.plainSecrets or not stub.AurasRestricted() then return v end
    return stub.Secret(v)
end
local function fillCalc(c, x)
    local P = stub.Plain
    local max, health = P(x.maxHealth) or 1, P(x.health) or 0
    local missing = math.max(0, max - health)
    local incoming, mine, ha = P(x.incoming) or 0, P(x.incomingMine) or 0, P(x.healAbsorbs) or 0
    if c.healAbsorbMode == 0 then
        local eaten = math.min(incoming, ha)
        incoming, ha = incoming - eaten, ha - eaten
    end
    local cap = c.healClamp == 0 and missing + (c.overflow - 1) * max or max
    local heals = math.min(incoming, cap)
    mine = c.healer and math.min(mine, heals) or 0
    local room = c.absorbClamp == 0 and math.max(0, missing - heals) or c.absorbClamp == 1 and missing or max
    local absorbs = P(x.absorbs) or 0
    local haCap = c.healAbsorbClamp == 0 and health or max
    c.v = { heals = heals, mine = mine, others = heals - mine, healsClamped = incoming > cap,
            absorb = math.min(absorbs, room), absorbClamped = absorbs > room,
            healAbsorb = math.min(ha, haCap), healAbsorbClamped = ha > haCap }
end
function stub.HealCalc(opts)
    local hc = { made = {} }
    local startMode = opts and opts.healAbsorbMode or 0
    for name, values in pairs(stub.HEAL_CALC_ENUMS) do Enum[name] = values end
    _G.CreateUnitHealPredictionCalculator = function()
        local c = { absorbClamp = 0, healClamp = 0, healAbsorbClamp = 0, healAbsorbMode = startMode, overflow = 1 }
        function c.SetDamageAbsorbClampMode(self, m) self.absorbClamp = m end
        function c.SetIncomingHealClampMode(self, m) self.healClamp = m end
        function c.SetHealAbsorbClampMode(self, m) self.healAbsorbClamp = m end
        function c.SetHealAbsorbMode(self, m) self.healAbsorbMode = m end
        function c.GetHealAbsorbMode(self) return self.healAbsorbMode end
        function c.SetIncomingHealOverflowPercent(self, p) self.overflow = p end
        function c.GetIncomingHeals(self)
            local v = self.v
            return calcOut(v.heals), calcOut(v.mine), calcOut(v.others), calcOut(v.healsClamped)
        end
        function c.GetDamageAbsorbs(self) return calcOut(self.v.absorb), calcOut(self.v.absorbClamped) end
        function c.GetHealAbsorbs(self) return calcOut(self.v.healAbsorb), calcOut(self.v.healAbsorbClamped) end
        fillCalc(c, {})
        hc.made[#hc.made + 1] = c
        return c
    end
    _G.UnitGetDetailedHealPrediction = function(u, healer, c)
        if isSecret(u) or isSecret(healer) then error("UnitGetDetailedHealPrediction refuses a secret argument", 2) end
        hc.lastHealer, c.healer = healer, healer
        fillCalc(c, U(u) or {})
    end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        _G.CreateUnitHealPredictionCalculator, _G.UnitGetDetailedHealPrediction = nil, nil
        for name in pairs(stub.HEAL_CALC_ENUMS) do Enum[name] = nil end
    end
    return hc
end
-- Death and connection checks refuse a missing unit, as in game.
_G.UnitIsDead = function(u)
    needUnit(u, "UnitIsDead", "local result = UnitIsDead(unit)")
    local x = U(u); if x then return x.dead == true end return false
end
_G.UnitIsDeadOrGhost = function(u)
    needUnit(u, "UnitIsDeadOrGhost", "local result = UnitIsDeadOrGhost(unit)")
    local x = U(u); if x then return x.dead == true or x.ghost == true end return false
end
-- The engine keeps a plate on a corpse you can loot (the loot sparkle and the
-- interact icon need one). The game's plate then shows only its widgets
-- (UpdateWidgetsOnlyMode in Blizzard_NamePlateUnitFrame, read at SetUnit).
_G.UnitNameplateShowsWidgetsOnly = function(u) local x = U(u); return x ~= nil and x.widgetsOnly == true end
_G.UnitIsGhost = function(u)
    needUnit(u, "UnitIsGhost", "local result = UnitIsGhost(unit)")
    local x = U(u); if x then return x.ghost == true end return false
end
-- A hunter's Feign Death: alive, lying down (stub.units.player.feign).
_G.UnitIsFeignDeath = function(u)
    needUnit(u, "UnitIsFeignDeath", "local result = UnitIsFeignDeath(unit)")
    local x = U(u); if x then return x.feign == true end return false
end
_G.UnitIsConnected = function(u)
    needUnit(u, "UnitIsConnected", "local isConnected = UnitIsConnected(unit)")
    local x = U(u); if x and x.offline ~= nil then return not x.offline end return true
end
-- Reset takes every hook off again, newest first. A hook left on a global kept
-- that whole loaded world alive (75 MB per Load, all walked by the garbage
-- collector) and ran for every world before it.
local hooks = {}
-- An addon's hook that the game's own code reaches (stub.inGame, the game's
-- Cooldown Manager in tests/cdmworld.lua) runs tainted, as it does in the client.
function stub.Hooked(fn, ...)
    if (stub.inGame or 0) > 0 and stub.IsAddonHandler(fn) then return Blizz.Tainted(fn, ...) end
    return fn(...)
end
_G.hooksecurefunc = function(tbl, name, fn)
    if type(tbl) == "string" then tbl, name, fn = _G, tbl, name end
    local orig = tbl[name]
    local hook = function(...)
        local r = { orig(...) }
        stub.Hooked(fn, ...)
        return unpack(r)
    end
    hooks[#hooks + 1] = { tbl = tbl, name = name, raw = rawget(tbl, name), hook = hook }
    tbl[name] = hook
end
local function unhookAll()
    for i = #hooks, 1, -1 do
        local h = hooks[i]
        -- A test that swapped in its own function after the hook keeps it.
        if rawget(h.tbl, h.name) == h.hook then rawset(h.tbl, h.name, h.raw) end
        hooks[i] = nil
    end
end

-- ---------------------------------------------------------------------
-- Buffs: the player's auras, weapon enchants, time, and the small client
-- helpers the buff bars use.
-- ---------------------------------------------------------------------

local wallClock, upClock = 1700000000, 1000.0
function stub.SetTime(wall, up)
    wallClock = wall or wallClock
    upClock = up or upClock
end
function stub.Advance(seconds)
    wallClock = wallClock + seconds
    upClock = upClock + seconds
end
-- Like the game's time(): a date table turns into its seconds.
_G.time = function(t) if type(t) == "table" then return os.time(t) end return wallClock end
_G.GetTime = function() return upClock end
_G.date = function(fmt, t) return os.date(fmt, t or wallClock) end
-- The server's clock, set apart from wallClock (the local clock) so tests can
-- tell them apart.
_G.GetGameTime = function() return (stub.gameTime or {})[1] or 0, (stub.gameTime or {})[2] or 0 end
function stub.SetGameTime(h, m) stub.gameTime = { h, m } end
_G.strtrim = function(s) return (string.gsub(s or "", "^%s*(.-)%s*$", "%1")) end
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
_G.tContains = function(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
_G.Mixin = function(obj, ...)
    for i = 1, select("#", ...) do
        for k, v in pairs((select(i, ...))) do obj[k] = v end
    end
    return obj
end
_G.IsInRaid = function() return stub.inRaid == true end
-- Players in the group, you included (0 when alone), as set by stub.SetGroup.
_G.GetNumGroupMembers = function() return stub.groupSize or 0 end
function stub.SetGroup(inGroup, inRaid, count)
    stub.inGroup = inGroup and true or false
    stub.inRaid = inRaid and true or false
    stub.groupSize = count
end
function stub.SetUnits(units) stub.units = units end
stub.MakeSecret = stub.Secret
_G.GetCursorPosition = function() return stub.cursorPos[1], stub.cursorPos[2] end

-- Chat bubbles: a plain list of frames handed out by stub.SetBubbles. Mark one
-- forbidden with __forbidden = true, as in an instance.
_G.C_ChatBubbles = { GetAllChatBubbles = function() return stub.bubbles or {} end }
function stub.SetBubbles(list) stub.bubbles = list end

-- The client's switch for what it draws in the world: nameplates and speech
-- bubbles. SetUIVisibility (Alt+Z) hides it along with UIParent, and the game
-- always calls SetUIVisibility(true) beside UIParent:Show() to bring both back.
-- SetInWorldUIVisibility flips it alone (Blizzard_Commentator). Lua can't read it.
stub.inWorldUI = true
_G.SetInWorldUIVisibility = function(v) stub.inWorldUI = v == true end
_G.SetUIVisibility = function(v)
    stub.inWorldUI = v == true
    if v then UIParent:Show() else UIParent:Hide() end
end

-- stub.SetAuras("player", "HELPFUL", { { name=, icon=, spellId=, expirationTime=, ... }, ... }).
-- Each read hands out a fresh copy, as the client does.
function stub.SetAuras(unit, filter, list)
    stub.auras[unit] = stub.auras[unit] or {}
    stub.auras[unit][filter] = list
end
stub.privateAnchors, stub.privateAnchorSeq = {}, 0
_G.C_UnitAuras = {
    GetAuraDataByIndex = function(unit, index, filter)
        if stub.auraReadsThrow then error("Auras cannot be accessed when secret while tainted") end
        local list = stub.auras[unit] and stub.auras[unit][filter]
        local a = list and list[index]
        if not a then return nil end
        local out = {}
        for k, v in pairs(a) do out[k] = v end
        if out.auraInstanceID == nil then out.auraInstanceID = index end
        if out.applications == nil then out.applications = 0 end
        if out.duration == nil then out.duration = 0 end
        if out.expirationTime == nil then out.expirationTime = 0 end
        return out
    end,
    -- The first aura on the unit with that spell id (helpful, then harmful), or
    -- nil. While auras are secret it quietly returns nothing, like the client
    -- (RequiresNonSecretAura), except for an aura the game never hides
    -- (stub.neverSecretAuras), which isn't secret in a fight either.
    GetUnitAuraBySpellID = function(unit, spellID)
        if stub.AurasRestricted() and not stub.neverSecretAuras[spellID] then return nil end
        for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
            local list = stub.auras[unit] and stub.auras[unit][filter]
            for _, a in ipairs(list or {}) do
                if a.spellId == spellID then
                    local out = {}
                    for k, v in pairs(a) do out[k] = v end
                    return out
                end
            end
        end
        return nil
    end,
    -- The first aura with that name under the filter (HELPFUL when none; |PLAYER
    -- = only yours). Quietly nothing while auras are secret (RequiresNonSecretAura).
    -- RequiresNonSecretAura: in combat and under restrictions only an aura the
    -- game never hides (stub.neverSecretAuras) comes back.
    GetAuraDataBySpellName = function(unit, name, filter)
        local restricted = stub.AurasRestricted()
        filter = filter or "HELPFUL"
        local kind = filter:find("HARMFUL") and "HARMFUL" or "HELPFUL"
        local mine = filter:find("PLAYER") ~= nil
        local list = stub.auras[unit] and stub.auras[unit][kind]
        for _, a in ipairs(list or {}) do
            if a.name == name and (not mine or a.sourceUnit == "player" or (a.sourceUnit == nil and a.isFromPlayerOrPlayerPet == true))
                and not (restricted and not stub.neverSecretAuras[a.spellId]) then
                local out = {}
                for k, v in pairs(a) do out[k] = v end
                return out
            end
        end
        return nil
    end,
    -- Private auras (boss debuffs): the client draws them on a frame the addon
    -- lends it. Checked against AddPrivateAuraAnchorArgs and PrivateAuraIconInfo
    -- (UnitConstantsDocumentation). Added and removed out of combat only.
    -- Container mode needs the game's own secure handshake, so it's refused.
    AddPrivateAuraAnchor = function(a)
        if stub.combat then error("AddPrivateAuraAnchor: not in combat (addon code)") end
        if type(a) ~= "table" then error("bad argument #1 to 'AddPrivateAuraAnchor' (table expected)") end
        if type(a.unitToken) ~= "string" then error("AddPrivateAuraAnchor: unitToken must be a string") end
        if type(a.auraIndex) ~= "number" then error("AddPrivateAuraAnchor: auraIndex must be a number") end
        if type(a.parent) ~= "table" or type(a.parent.GetObjectType) ~= "function" then
            error("AddPrivateAuraAnchor: parent must be a frame")
        end
        if a.isContainer == true then error("AddPrivateAuraAnchor: container anchors are the game's own") end
        local info = a.iconInfo
        if info ~= nil then
            if type(info) ~= "table" or type(info.iconAnchor) ~= "table" or type(info.iconWidth) ~= "number"
               or type(info.iconHeight) ~= "number" then
                error("AddPrivateAuraAnchor: iconInfo needs iconAnchor, iconWidth, iconHeight")
            end
            if type(info.iconAnchor.point) ~= "string" or type(info.iconAnchor.relativeTo) ~= "table" then
                error("AddPrivateAuraAnchor: iconAnchor needs point and relativeTo")
            end
        end
        stub.privateAnchorSeq = stub.privateAnchorSeq + 1
        stub.privateAnchors[stub.privateAnchorSeq] = a
        return stub.privateAnchorSeq
    end,
    RemovePrivateAuraAnchor = function(id)
        if stub.combat then error("RemovePrivateAuraAnchor: not in combat (addon code)") end
        if type(id) ~= "number" then error("bad argument #1 to 'RemovePrivateAuraAnchor' (number expected)") end
        stub.privateAnchors[id] = nil
    end,
    AuraIsPrivate = function() return false end,
}
-- The private aura anchors held now, { args, ... }, for unit (all if nil).
function stub.PrivateAnchors(unit)
    local out = {}
    for _, a in pairs(stub.privateAnchors) do
        if unit == nil or a.unitToken == unit then out[#out + 1] = a end
    end
    return out
end
-- The client's own answer to "are auras secret now?" (SecretPredicateAPI): yes in
-- combat and under any restriction except chat lockdown.
_G.C_Secrets = _G.C_Secrets or {}
C_Secrets.ShouldAurasBeSecret = function() return stub.AurasRestricted() end
-- A spell's aura secrecy (SecretWrapperConstants). Only the ids a test lists in
-- stub.neverSecretAuras are never secret, the rest are contextual. The client's
-- aura containers only let a debuff on a friend be picked by spell id when it's
-- never secret (AuraContainerUtil.CanApplyIdentityCandidateFilters, copied in
-- tests/aura_rules.lua).
_G.Enum.SecrecyLevel = { NeverSecret = 0, AlwaysSecret = 1, ContextuallySecret = 2 }
stub.neverSecretAuras = {}
C_Secrets.GetSpellAuraSecrecy = function(sid)
    if issecretvalue and issecretvalue(sid) then error("GetSpellAuraSecrecy: secret argument") end
    return stub.neverSecretAuras[sid] and Enum.SecrecyLevel.NeverSecret or Enum.SecrecyLevel.ContextuallySecret
end
-- Whether a spell's aura reads secret right now (SecretPredicateAPI): yes in
-- combat and under a restriction, unless the game never hides it.
C_Secrets.ShouldSpellAuraBeSecret = function(sid)
    if issecretvalue and issecretvalue(sid) then error("ShouldSpellAuraBeSecret: secret argument") end
    if stub.neverSecretAuras[sid] then return false end
    return stub.AurasRestricted()
end
_G.Enum.StartTimerType = { PvPBeginTimer = 0, ChallengeModeCountdown = 1, PlayerCountdown = 2, PlunderstormCountdown = 3 }
_G.Enum.WeaponSlot = { MainHand = 0, OffHand = 1, Ranged = 2 }
_G.Enum.ItemEnchantType = { None = 0, Permanent = 1, Temporary = 2, Imbue = 3 }
_G.Enum.PlayerSwingType = { MainHand = 0, OffHand = 1, Ranged = 2 }
-- The minimap's tracking filters (the game's MinimapConstantsDocumentation): the ones tests use.
_G.Enum.MinimapTrackingFilter = { Unfiltered = 0, Auctioneer = 1, Banker = 2, TaxiNode = 8, Mailbox = 64, Target = 16384, Focus = 32768, QuestPOIs = 65536 }
function stub.SetWeaponEnchants(list) stub.weaponEnchants = list or {} end
_G.C_Item = {
    -- The item onto the cursor, as the game's PickupItem does.
    PickupItem = function(item) stub.cursor = { "item", item } end,
    GetWeaponEnchantInfo = function(slotID)
        local out = {}
        for _, e in ipairs(stub.weaponEnchants) do
            if e.slot == slotID then
                out[#out + 1] = { hasEnchant = true, timeLeft = e.timeLeft, charges = e.charges or 0,
                    enchantType = e.enchantType or 2, enchantIconID = e.enchantIconID, enchantID = e.enchantID or 19 }
            end
        end
        return out
    end,
}
-- The client's English names for item classes and the subclasses the bag
-- search reads (ItemClass / ItemSubClass), and its equip slot names (as the
-- INVTYPE_* globals; a test sets them with stub.SlotNames(), since other
-- modules' samples draw them).
stub.ITEM_CLASSES = { [0] = "Consumable", "Container", "Weapon", "Gem", "Armor", "Reagent", "Projectile", "Trade Goods",
    "Item Enhancement", "Recipe", "Money", "Quiver", "Quest", "Key", "Permanent", "Miscellaneous", "Glyph",
    "Battle Pets", "WoW Token", "Profession" }
stub.ITEM_SUBCLASSES = {
    [0] = { [0] = "Consumable", "Potion", "Elixir", "Flask", "Scroll", "Food & Drink", "Item Enhancement", "Bandage", "Other" },
    [2] = { [0] = "One-Handed Axes", "Two-Handed Axes", "Bows", "Guns", "One-Handed Maces", "Two-Handed Maces",
            "Polearms", "One-Handed Swords", "Two-Handed Swords", "Warglaives", "Staves", nil, nil, "Fist Weapons",
            "Miscellaneous", "Daggers", "Thrown", nil, "Crossbows", "Wands", "Fishing Poles" },
    [4] = { [0] = "Miscellaneous", "Cloth", "Leather", "Mail", "Plate", "Cosmetic", "Shields", "Librams", "Idols",
            "Totems", "Sigils", "Relic" },
    [7] = { "Parts", "Explosives", "Devices", "Jewelcrafting", "Cloth", "Leather", "Metal & Stone", "Cooking",
            "Herb", "Elemental", "Other", "Enchanting", "Materials", [16] = "Inscription", [18] = "Optional Reagents" },
    [9] = { [0] = "Book", "Leatherworking", "Tailoring", "Engineering", "Blacksmithing", "Cooking", "Alchemy",
            "First Aid", "Enchanting", "Fishing", "Jewelcrafting", "Inscription" },
    [15] = { [0] = "Junk", "Reagent", "Companion Pets", "Holiday", "Other", "Mount", "Mount Equipment" },
}
C_Item.GetItemClassInfo = function(classID)
    if issecretvalue and issecretvalue(classID) then error("GetItemClassInfo: secret argument") end
    return stub.ITEM_CLASSES[classID]
end
C_Item.GetItemSubClassInfo = function(classID, subClassID)
    if issecretvalue and (issecretvalue(classID) or issecretvalue(subClassID)) then
        error("GetItemSubClassInfo: secret argument")
    end
    local subs = stub.ITEM_SUBCLASSES[classID]
    local name = subs and subs[subClassID]
    if name then return name, false end
end
stub.SLOT_NAMES = { INVTYPE_HEAD = "Head", INVTYPE_NECK = "Neck", INVTYPE_SHOULDER = "Shoulder",
    INVTYPE_BODY = "Shirt", INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest", INVTYPE_WAIST = "Waist",
    INVTYPE_LEGS = "Legs", INVTYPE_FEET = "Feet", INVTYPE_WRIST = "Wrist", INVTYPE_HAND = "Hands",
    INVTYPE_FINGER = "Finger", INVTYPE_TRINKET = "Trinket", INVTYPE_WEAPON = "One-Hand", INVTYPE_RANGED = "Ranged",
    INVTYPE_CLOAK = "Back", INVTYPE_2HWEAPON = "Two-Hand", INVTYPE_BAG = "Bag", INVTYPE_TABARD = "Tabard",
    INVTYPE_WEAPONMAINHAND = "Main Hand", INVTYPE_WEAPONOFFHAND = "Off Hand", INVTYPE_HOLDABLE = "Held In Off-hand",
    INVTYPE_SHIELD = "Off Hand", INVTYPE_AMMO = "Ammo", INVTYPE_THROWN = "Thrown", INVTYPE_RANGEDRIGHT = "Ranged",
    INVTYPE_QUIVER = "Quiver", INVTYPE_RELIC = "Relic", INVTYPE_PROFESSION_TOOL = "Profession Tool",
    INVTYPE_PROFESSION_GEAR = "Profession Equipment" }
function stub.SlotNames()
    for slot, name in pairs(stub.SLOT_NAMES) do _G[slot] = name end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        for slot in pairs(stub.SLOT_NAMES) do _G[slot] = nil end
    end
end
-- Items a test knows: stub.SetItems{ [link] = { id, quality, kind, sub, equip,
-- icon, class, level, dressable } }. C_Item answers from it the way the
-- client's does (MayReturnNothing: nothing for an unknown item), quality
-- colors are the game's own (ColorManager's item quality table), and each
-- refuses a secret argument as the docs say.
stub.QUALITY_COLORS = {
    [0] = { 0.616, 0.616, 0.616 }, [1] = { 1, 1, 1 }, [2] = { 0.118, 1, 0 }, [3] = { 0, 0.439, 0.867 },
    [4] = { 0.639, 0.208, 0.933 }, [5] = { 1, 0.502, 0 }, [6] = { 0.902, 0.8, 0.502 }, [7] = { 0, 0.8, 1 },
}
local function itemArg(name, v)
    if issecretvalue and issecretvalue(v) then error(name .. ": secret argument") end
    return stub.items and stub.items[v]
end
-- The character's skills as C_SkillInfo lists them, headers and lines in the
-- game's order: stub.SetSkills{ { name = "Professions", isHeader = true },
-- { name = "Herbalism", rank = 125, maxRank = 150 } }. Each answer has the
-- docs' SkillLineAttributes fields.
function stub.SetSkills(list)
    _G.C_SkillInfo = type(_G.C_SkillInfo) == "table" and _G.C_SkillInfo or {}
    C_SkillInfo.GetNumSkillLines = function() return #list end
    C_SkillInfo.GetSkillLineInfo = function(i)
        if issecretvalue and issecretvalue(i) then error("GetSkillLineInfo: secret argument") end
        local s = list[i]
        if not s then return nil end
        return { skillID = s.skillID or i, name = s.name or "", isHeader = s.isHeader == true,
            isCollapsed = s.isCollapsed == true, rank = s.rank or 0, tempPoints = 0, modifier = s.modifier or 0,
            maxRank = s.maxRank or 0, isAbandonable = false, stepCost = 0, rankCost = 0, minLevel = 0, costType = 0,
            parentSkillLineID = s.parentSkillLineID or 0, skillLineCategoryID = s.skillLineCategoryID or 11,
            description = "" }
    end
end
function stub.SetItems(list)
    stub.items = list
    C_Item.GetItemInfoInstant = function(link)
        local it = itemArg("GetItemInfoInstant", link)
        if it then return it.id, it.kind, it.sub, it.equip or "", it.icon or 134400, it.class or 0, it.subClass or 0 end
    end
    C_Item.GetItemQualityByID = function(link)
        local it = itemArg("GetItemQualityByID", link)
        return it and it.quality
    end
    C_Item.GetItemQualityColor = function(q)
        local c = stub.QUALITY_COLORS[q] or stub.QUALITY_COLORS[1]
        local function h(v) return math.floor(v * 255 + 0.5) end
        return c[1], c[2], c[3], string.format("ff%02x%02x%02x", h(c[1]), h(c[2]), h(c[3]))
    end
    C_Item.GetDetailedItemLevelInfo = function(link)
        local it = itemArg("GetDetailedItemLevelInfo", link)
        if it and it.level then return it.level, false, it.level end
    end
    C_Item.IsDressableItemByID = function(link)
        local it = itemArg("IsDressableItemByID", link)
        return it ~= nil and it.dressable == true
    end
end

-- A tooltip's text lines, as GameTooltipTemplate names them.
function Widget:GetLeftLine(i)
    local name = self:GetName()
    return name and _G[name .. "TextLeft" .. i] or nil
end

-- Money on a tooltip as the game puts it there (Blizzard_MoneyFrame
-- MoneyFrame.lua SetTooltipMoney, GameTooltip_ClearMoney): a blank line, then
-- <tooltip>MoneyFrame<n> (TooltipMoneyFrameTemplate: PrefixText, SuffixText)
-- anchored to that line's left text, its amount in staticMoney.
-- shownMoneyFrames is a count, cleared to nil on OnTooltipCleared and OnHide.
_G.GameTooltip_AddBlankLinesToTooltip = function(tooltip, numLines)
    for _ = 1, numLines or 0 do tooltip:AddLine(" ") end
end
_G.MoneyFrame_Update = function(frameName, money)
    local frame = type(frameName) == "table" and frameName or _G[frameName]
    if frame then frame.staticMoney = money end
end
_G.SetTooltipMoney = function(frame, money, kind, prefixText, suffixText)
    GameTooltip_AddBlankLinesToTooltip(frame, 1)
    local numLines = frame:NumLines()
    frame.numMoneyFrames = frame.numMoneyFrames or 0
    frame.shownMoneyFrames = frame.shownMoneyFrames or 0
    local name = frame:GetName() .. "MoneyFrame" .. (frame.shownMoneyFrames + 1)
    local moneyFrame = _G[name]
    if not moneyFrame then
        frame.numMoneyFrames = frame.numMoneyFrames + 1
        moneyFrame = new("Frame", name, frame)
        moneyFrame:SetSize(128, 13)
        moneyFrame.PrefixText = moneyFrame:CreateFontString(name .. "PrefixText", "ARTWORK")
        moneyFrame.SuffixText = moneyFrame:CreateFontString(name .. "SuffixText", "ARTWORK")
    end
    moneyFrame.PrefixText:SetText(prefixText)
    moneyFrame.SuffixText:SetText(suffixText)
    moneyFrame:ClearAllPoints()
    moneyFrame:SetPoint("LEFT", frame:GetLeftLine(numLines), "LEFT", prefixText and 4 or 0, 0)
    moneyFrame:Show()
    frame.shownMoneyFrames = frame.shownMoneyFrames + 1
    MoneyFrame_Update(moneyFrame:GetName(), money)
    frame.hasMoney = 1
end
_G.GameTooltip_ClearMoney = function(self)
    if not self.shownMoneyFrames then return end
    for i = 1, self.shownMoneyFrames do
        local moneyFrame = _G[self:GetName() .. "MoneyFrame" .. i]
        if moneyFrame then moneyFrame:Hide() end
    end
    self.shownMoneyFrames = nil
end

-- A compare tooltip as the game's ShoppingTooltipTemplate makes it: an
-- "Equipped" tab (CompareHeader, with its Label) on its top edge, hidden again
-- whenever the tooltip is cleared, and no GetItem (TooltipDataHandlerMixin only).
function stub.CompareTooltip(name)
    local tip = new("GameTooltip", name, UIParent)
    tip.NineSlice = new("Frame", nil, tip)
    tip:SetFrameLevel(2)
    local h = new("Frame", nil, tip)
    h:SetFrameLevel(1)
    h:SetSize(100, 22)
    h:SetPoint("BOTTOMLEFT", tip, "TOPLEFT", 0, -1)
    h.Label = h:CreateFontString(nil, "ARTWORK")
    h:Hide()
    tip.CompareHeader = h
    tip:SetScript("OnTooltipCleared", function(self)
        GameTooltip_ClearMoney(self)
        self.CompareHeader:Hide()
    end)
    tip:Hide()
    return tip
end

-- The one temporary enchant on an inventory slot, or nothing: oils, stones,
-- poisons (enchantType Temporary, 2). WoW Forever's shaman imbues (Imbue, 3)
-- aren't included. The aura container's weapon slots read this
-- (Blizzard_AuraContainerEnchantments.lua). An entry with `temporary = true` is
-- included whatever its enchantType: on Forever, rogue poisons show both in the
-- container's slot and as a non-Temporary enchant in GetWeaponEnchantInfo, so
-- they were seen twice in game.
local INV_TO_WEAPON = { [16] = 0, [17] = 1, [18] = 2 }
-- The coin icon for an amount (C_CurrencyInfo.GetCoinIcon; this client has no
-- global GetCoinIcon): gold from 1 gold, silver from 1 silver, else copper.
stub.COIN_ICONS = { gold = 133784, silver = 133786, copper = 133788 }
_G.C_CurrencyInfo = _G.C_CurrencyInfo or {}
C_CurrencyInfo.GetCoinIcon = function(amount)
    assert(type(amount) == "number", "bad argument #1 to 'GetCoinIcon'")
    if amount >= 10000 then return stub.COIN_ICONS.gold end
    if amount >= 100 then return stub.COIN_ICONS.silver end
    return stub.COIN_ICONS.copper
end
_G.C_PaperDollInfo = _G.C_PaperDollInfo or {}
C_PaperDollInfo.GetTemporaryEnchantmentInfo = function(inv)
    for _, e in ipairs(stub.weaponEnchants or {}) do
        if e.slot == INV_TO_WEAPON[inv] and (e.temporary or (e.enchantType or 2) == 2) then
            return { enchantID = e.enchantID or 19, hasExpirationTime = true, remainingTimeMs = e.timeLeft,
                chargesRemaining = e.charges or 0 }
        end
    end
end
_G.GetInventoryItemTexture = function(_, slot) return "tex:" .. tostring(slot) end
-- The game's icon lists: each call adds its icons to the table it's given,
-- file ids or file names without the folder (Blizzard_FrameXMLBase/IconDataProvider.lua).
stub.icons = { looseItem = {}, item = { "INV_Sword_04", 135274, 135275 }, looseSpell = {}, spell = { 136243, "Spell_Nature_Heal" } }
local function iconFiller(kind)
    return function(t) for _, icon in ipairs(stub.icons[kind]) do t[#t + 1] = icon end end
end
_G.GetLooseMacroItemIcons, _G.GetMacroItemIcons = iconFiller("looseItem"), iconFiller("item")
_G.GetLooseMacroIcons, _G.GetMacroIcons = iconFiller("looseSpell"), iconFiller("spell")

-- ---------------------------------------------------------------------
-- Reset and load
-- ---------------------------------------------------------------------

-- The game's range and usable watchers. Each runs the game's own button code on
-- every frame it holds (ActionBarButtonRangeCheckFrameMixin).
local function watcher(name, range)
    local w = CreateFrame("Frame", name)
    w.actions = {}
    function w:RegisterFrame(a, f)
        self.actions[a] = self.actions[a] or {}
        if self.actions[a][f] then return end
        self.actions[a][f] = f
        if range then C_ActionBar.EnableActionRangeCheck(a, true) end
    end
    function w:UnregisterFrame(a, f)
        if not (self.actions[a] and self.actions[a][f]) then return end
        self.actions[a][f] = nil
        if range then C_ActionBar.EnableActionRangeCheck(a, false) end
    end
    _G[name] = w
end

-- The game's action slot API (HasAction ... C_SpellActivationOverlay). Worlds call
-- it again to replace the simpler versions world() sets.
function stub.ActionSlots(slots)
    -- Action slots: stub.slots[slot] = { texture, count, text, usable (false:
    -- can't be used now), noMana, current, autorepeat, attack, equipped,
    -- cooldown, gcd (the cooldown is only the GCD), charges, loc, locReplaces,
    -- inRange, flyout, spellID, macro, item, cdStart/cdDuration (the cooldown's
    -- times, else 100 and 10), chargesNow/chargesMax/chargeStart/chargeDuration
    -- (else 1 of 2, the next one coming at the cooldown's times) }. In combat,
    -- counts and cooldown times come back secret and isOnGCD is missing, as in
    -- the client.
    -- stub.spellCooldowns[spellID] = "gcd" or "real" for C_Spell.
    stub.slots = slots or { [2] = { texture = "tex2", spellID = 2 }, [3] = { texture = "tex3", spellID = 3 } }
    stub.overlay, stub.rangeChecks, stub.macroSpells, stub.spellCooldowns = {}, {}, {}, {}
    local function S(slot) return stub.slots[slot] end
    -- stub.secretTimes makes them secret even outside lockdown, as when a /reload
    -- in a fight loads the files before combat lockdown comes back.
    local function secret(v) if stub.combat or stub.secretTimes then return stub.Secret(v) end return v end
    local function duration(slot, kind) return { slot = slot, kind = kind } end
    _G.HasAction = function(slot) return S(slot) ~= nil end
    _G.GetActionTexture = function(slot) local s = S(slot); return s and s.texture end
    _G.GetActionText = function(slot) local s = S(slot); return s and s.text end
    _G.IsCurrentAction = function(slot) local s = S(slot); return s ~= nil and s.current == true end
    _G.IsAutoRepeatAction = function(slot) local s = S(slot); return s ~= nil and s.autorepeat == true end
    _G.IsAttackAction = function(slot) local s = S(slot); return s ~= nil and s.attack == true end
    _G.IsEquippedAction = function(slot) local s = S(slot); return s ~= nil and s.equipped == true end
    _G.IsUsableAction = function(slot)
        local s = S(slot)
        if not s then return false, false end
        return s.usable ~= false and not s.noMana, s.noMana == true
    end
    _G.IsActionInRange = function(slot) local s = S(slot); if s then return s.inRange end end
    _G.GetActionInfo = function(slot)
        local s = S(slot)
        if not s then return nil end
        if s.flyout then return "flyout", s.flyout end
        -- The game hands a macro's spell straight back with subType "spell"
        -- (ActionButton.lua's spell alerts read it that way). A macro with no
        -- spell: what the client gives is a guess here.
        if s.macro then
            local sid = stub.macroSpells[s.macro]
            if sid then return "macro", sid, "spell" end
            return "macro", s.macro, ""
        end
        if s.item then return "item", s.item end
        return "spell", s.spellID
    end
    _G.GetMacroSpell = function(i) return stub.macroSpells[i] end
    -- The game's PlaceAction: what the cursor holds goes into the slot and what
    -- the slot held goes onto the cursor.
    _G.PlaceAction = function(slot)
        local held, old = stub.cursor, stub.slots[slot]
        if not held then return end
        if held[1] == "spell" then
            stub.slots[slot] = { texture = "tex" .. held[2], spellID = held[2] }
        elseif held[1] == "item" then
            stub.slots[slot] = { texture = "tex" .. held[2], item = held[2] }
        else
            stub.slots[slot] = nil
        end
        stub.cursor = old and old.spellID and { "spell", old.spellID } or nil
    end
    _G.C_ActionBar = {
    -- The game's button Update calls these, not the old globals.
        HasAction = HasAction,
        GetActionTexture = GetActionTexture,
        IsAttackAction = IsAttackAction,
        IsCurrentAction = IsCurrentAction,
        IsAutoRepeatAction = IsAutoRepeatAction,
        GetActionDisplayCount = function(slot)
            local s = S(slot)
            if s and s.count then return secret(tostring(s.count)) end
            return ""
        end,
        GetActionCooldown = function(slot)
            local s = S(slot)
            return { isActive = s ~= nil and s.cooldown == true, isEnabled = true,
                     startTime = secret(s and s.cdStart or 100), duration = secret(s and s.cdDuration or 10),
                     isOnGCD = (not stub.combat and s ~= nil and s.gcd == true) or nil }
        end,
        GetActionCooldownDuration = function(slot) return duration(slot, "cooldown") end,
        GetActionCharges = function(slot)
            local s = S(slot)
            local has = s ~= nil and s.charges == true
            return { isActive = has, currentCharges = secret(has and s.chargesNow or 1),
                     maxCharges = secret(has and (s.chargesMax or 2) or 0),
                     cooldownStartTime = secret(has and (s.chargeStart or s.cdStart) or 100),
                     cooldownDuration = secret(has and (s.chargeDuration or s.cdDuration) or 10) }
        end,
        GetActionChargeDuration = function(slot) return duration(slot, "charges") end,
        GetActionLossOfControlCooldownInfo = function(slot)
            local s = S(slot)
            return { isActive = s ~= nil and s.loc == true, shouldReplaceNormalCooldown = s ~= nil and s.locReplaces == true,
                     startTime = secret(1) }
        end,
        GetActionLossOfControlCooldownDuration = function(slot) return duration(slot, "loc") end,
        EnableActionRangeCheck = function(slot, on) stub.rangeChecks[slot] = on end,
        -- Every action slot holding this spell, in any bar set (empty when none).
        FindSpellActionButtons = function(spellID)
            local out = {}
            for slot, s in pairs(stub.slots) do
                if s.spellID == spellID and not s.macro and not s.item then out[#out + 1] = slot end
            end
            table.sort(out)
            return out
        end,
    }
    -- One loss of control on you per slot it locks (plain, no secret flag in the docs).
    _G.C_LossOfControl = _G.C_LossOfControl or {}
    C_LossOfControl.GetActiveLossOfControlDataCount = function()
        local n = 0
        for _, s in pairs(stub.slots) do if s.loc then n = n + 1 end end
        return n
    end
    -- A GCD gives a plain isOnGCD = true. A real cooldown leaves it out.
    _G.C_Spell = _G.C_Spell or {}
    C_Spell.GetSpellCooldown = function(id)
        local k = stub.spellCooldowns[id]
        return { isActive = k ~= nil, isOnGCD = (k == "gcd") or nil, isEnabled = true,
                 startTime = secret(100), duration = secret(10) }
    end
    _G.C_SpellActivationOverlay = { IsSpellOverlayed = function(id) return stub.overlay[id] == true end }
end

-- The spell reads Proc Alerts watches, installed by a test that wants them
-- (other areas' tests keep these missing, as before). As the game's docs say,
-- none carries a secret flag: stub.secretSpellReads = true makes each answer
-- secret anyway, the worst case Proc Alerts must survive.
--   stub.spellUsable[id] = { usable, noPower }   (C_Spell.IsSpellUsable; default false, false)
--   stub.castTimes[id] = milliseconds             (C_Spell.GetSpellInfo().castTime)
--   stub.spellCosts[id] = { { cost = n } }        (C_Spell.GetSpellPowerCost, made by Reset)
--   stub.knownSpells[id] = true                   (IsPlayerSpell, C_SpellBook.IsSpellKnown)
--   stub.spellCooldowns[id] = true | "gcd"        (C_Spell.GetSpellCooldown's isActive / isOnGCD)
function stub.SpellReads()
    stub.spellUsable, stub.castTimes, stub.spellCosts = {}, {}, {}
    stub.spellCooldowns, stub.secretSpellReads = {}, nil
    local function maybe(v)
        if stub.secretSpellReads and v ~= nil then return stub.Secret(v) end
        return v
    end
    C_Spell.IsSpellUsable = function(id)
        local u = stub.spellUsable[id]
        return maybe(u ~= nil and u[1] == true), maybe(u ~= nil and u[2] == true)
    end
    C_Spell.GetSpellInfo = function(id)
        -- By name the game answers with the spell of that name in your spellbook.
        if type(id) == "string" then
            for sid, sp in pairs(stub.spells or {}) do
                if sp.name == id and stub.knownSpells[sid] then return { name = id, castTime = 0, spellID = sid } end
            end
            return nil
        end
        local s, ct = stub.spells and stub.spells[id], stub.castTimes[id]
        if s == nil and ct == nil and not stub.knownSpells[id] then return nil end
        return { name = s and s.name or tostring(id), castTime = maybe(ct or 0), spellID = id }
    end
    C_Spell.GetSpellPowerCost = function(id)
        local t = stub.spellCosts[id]
        if t == nil then return nil end
        return maybe(t)
    end
    C_Spell.GetSpellCooldown = function(id)
        local k = stub.spellCooldowns[id]
        local plain = stub.inGame > 0 or not stub.AurasRestricted()
        return { isActive = k ~= nil, isOnGCD = (k == "gcd") or nil, isEnabled = true,
                 startTime = plain and 100 or stub.Secret(100), duration = plain and 10 or stub.Secret(10) }
    end
    _G.IsPlayerSpell = function(id) return stub.knownSpells[id] == true end
end

-- Bags and gear for the buff reminder, installed by a test that wants them:
--   stub.bagItems[itemID] = count        (C_Item.GetItemCount)
--   stub.itemSpells[itemID] = { name, spellID }   (C_Item.GetItemSpell: the buff it gives)
--   stub.equipped[slot] = { id, class, subClass }  (GetInventoryItemID, and
--       C_Item.GetItemInfoInstant for that id: class 2 = a weapon)
function stub.BagReads()
    stub.bagItems, stub.itemSpells, stub.equipped = {}, {}, {}
    stub.bagSaved = stub.bagSaved or { C_Item.GetItemCount, C_Item.GetItemSpell, _G.GetInventoryItemID, C_Item.GetItemInfoInstant }
    C_Item.GetItemCount = function(item)
        if issecretvalue and issecretvalue(item) then error("GetItemCount: secret argument") end
        return stub.bagItems[item] or 0
    end
    C_Item.GetItemSpell = function(item)
        local s = stub.itemSpells[item]
        if s then return s[1], s[2] end
    end
    _G.GetInventoryItemID = function(_, slot)
        local e = stub.equipped[slot]
        return e and e.id
    end
    local instant = stub.bagSaved[4]
    C_Item.GetItemInfoInstant = function(item)
        for _, e in pairs(stub.equipped) do
            if e.id == item then return e.id, "", "", e.equipLoc or "", 134400, e.class or 2, e.subClass or 7 end
        end
        local info = stub.itemInfo[item]
        if info then return item, "", "", "", 134400, info.class or 0, info.subClass or 0 end
        if instant then return instant(item) end
    end
    --   stub.bagSlots = { { id, count } }    (C_Container, one bag)
    --   stub.itemInfo[itemID] = { minLevel, ilvl, class }   (C_Item.GetItemInfo's 4th and 5th returns)
    --   stub.itemCooldowns[itemID] = { start, duration }
    stub.bagSlots, stub.itemInfo, stub.itemCooldowns = {}, {}, {}
    stub.bagSaved.container = stub.bagSaved.container or { _G.C_Container, C_Item.GetItemInfo, C_Item.GetItemCooldown,
                                                           C_Item.IsItemDataCachedByID }
    _G.C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and #stub.bagSlots or 0 end,
        GetContainerItemID = function(bag, slot) local s = bag == 0 and stub.bagSlots[slot]; return s and s.id end,
        GetContainerItemInfo = function(bag, slot)
            local s = bag == 0 and stub.bagSlots[slot]
            if s then return { itemID = s.id, stackCount = s.count or 1 } end
        end,
    }
    C_Item.GetItemInfo = function(item)
        local info = stub.itemInfo[item]
        if info then return "Item " .. item, "", 1, info.ilvl or 1, info.minLevel or 1 end
    end
    C_Item.GetItemCooldown = function(item)
        local c = stub.itemCooldowns[item]
        if c then return c[1], c[2], true end
        return 0, 0, true
    end
    C_Item.IsItemDataCachedByID = function() return true end
end

-- Globals Reset clears (the addon under test and its saved variables). Another addon that copies this file changes the list.
stub.RESET_GLOBALS = { "DaylightUIDB", "DaylightUIAuctionDB", "DaylightUI", "SLASH_DAYLIGHTUI1", "UnitPosition" }
-- stub.feelOwner is the table whose .Win.Feel FinishFade settles (nil = DaylightUI).
stub.feelOwner = nil
-- loadFiles(dir, files, addonName, ns, after) loads an addon's files like the client (defined below).

function stub.Reset()
    unhookAll()
    -- What a test world put in place beyond the fake game (tests/cdmworld.lua) goes with it.
    for _, undo in ipairs(stub.onReset or {}) do undo() end
    stub.onReset, stub.inGame = {}, 0
    for _, n in ipairs(named) do _G[n] = nil end
    for i = #frames, 1, -1 do frames[i] = nil end
    kids, byEvent = {}, {}
    updaters, isUpdater = {}, {}
    for i = #named, 1, -1 do named[i] = nil end
    for i = #timers, 1, -1 do timers[i] = nil end
    stub.tickers = {}
    stub.ResetTimers()
    stub.chat, stub.errors, stub.modifiedClicks = {}, {}, {}
    stub.units, stub.loadedAddOns, stub.unknownEvents = {}, {}, {}
    -- The client's check of an event name, the same one RegisterEvent makes.
    _G.C_EventUtils = { IsEventValid = function(e)
        if type(e) ~= "string" or stub.unknownEvents[e] then return false end
        return stub.docEvents == nil or stub.docEvents[e] == true
    end }
    stub.spells = {}
    stub.keyDownCVar = nil
    stub.inWorldUI, stub.bubbles = true, nil
    stub.installedAddOns = {}
    stub.addonMeta = {}
    stub.addonState = {}
    stub.combat, stub.noAuraContainer, stub.shift, stub.ctrl, stub.alt = false, false, nil, nil, nil
    stub.totems = {}
    stub.privateAnchors, stub.privateAnchorSeq = {}, 0
    stub.refuseAuraFilters = nil
    stub.restrictions, stub.inRestrictionDispatch = {}, false
    stub.lockErrors, stub.lockSites = 0, {}
    stub.secure, stub.inSecure = false, 0
    stub.focus = nil
    stub.conditions, stub.drivers, stub.frozenGroup = {}, {}, nil
    stub.TEMPLATES = {}
    for k, v in pairs(BASE_TEMPLATES) do stub.TEMPLATES[k] = v end
    stub.bindings, stub.overrides, stub.keysDown = {}, {}, {}
    -- The game's action button parts: its two event frames, the key handlers
    -- Bindings.xml calls (the addon hooks them), and the page indexes.
    stub.quickClicks, stub.forms = {}, 0
    stub.secretTimes, stub.gameButtonsLoaded = false, false
    _G.ActionBarButtonEventsFrame = new("Frame", "ActionBarButtonEventsFrame")
    ActionBarButtonEventsFrame.frames = {}
    ActionBarButtonEventsFrame:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    _G.ActionBarActionEventsFrame = new("Frame", "ActionBarActionEventsFrame")
    ActionBarActionEventsFrame:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN")
    watcher("ActionBarButtonRangeCheckFrame", true)
    watcher("ActionBarButtonUsableWatcherFrame", false)
    _G.ActionButtonDown = function() end
    _G.ActionButtonUp = function() end
    _G.MultiActionButtonDown = function() end
    _G.MultiActionButtonUp = function() end
    _G.GetNumShapeshiftForms = function() return stub.forms or 0 end
    _G.GetOverrideBarIndex = function() return 33 end
    _G.GetVehicleBarIndex = function() return 31 end
    _G.GetTempShapeshiftBarIndex = function() return 32 end
    stub.ActionSlots({})
    stub.reloaded = nil
    _G.ReloadUI = function() stub.reloaded = true end
    stub.inGroup, stub.inRaid, stub.groupSize = false, false, nil
    -- Your PvP flag's countdown: stub.pvpTimer = milliseconds left, nil while
    -- it isn't running (GetPVPTimer answers milliseconds, as the game's player
    -- frame reads it). Changing it doesn't fire PVP_TIMER_UPDATE by itself.
    stub.pvpTimer = nil
    _G.IsPVPTimerRunning = function() return stub.pvpTimer ~= nil end
    _G.GetPVPTimer = function() return stub.pvpTimer or 0 end
    _G.UnitIsPVPFreeForAll = function(u)
        needUnit(u, "UnitIsPVPFreeForAll", "local result = UnitIsPVPFreeForAll(unit)")
        local x = U(u); return x ~= nil and x.ffa == true
    end
    -- Where the player is (stub.SetInstance). nil = the open world.
    stub.instance = nil
    _G.IsInInstance = function() local k = stub.instance or "none"; return k ~= "none", k end
    -- The game's 11 returns (name, type, difficultyID, difficultyName, maxPlayers,
    -- dynamicDifficulty, isDynamic, instanceID, groupSize, lfgDungeonID,
    -- hasWorldTier); stub.difficulty is the difficulty id (0 in the open world).
    stub.difficulty = nil
    -- The minimap's trackers (C_Minimap): stub.tracking = { { spellID, filterID, type, active, name } }.
    -- SetTracking fires MINIMAP_UPDATE_TRACKING, as the game does.
    stub.tracking, stub.trackingSets = {}, 0
    _G.C_Minimap = {
        GetNumTrackingTypes = function() return #stub.tracking end,
        GetTrackingFilter = function(i)
            if issecretvalue and issecretvalue(i) then error("GetTrackingFilter: secret argument") end
            local t = stub.tracking[i]
            if not t then return nil end
            return { spellID = t.spellID, filterID = t.filterID }
        end,
        SetTracking = function(i, on)
            if issecretvalue and (issecretvalue(i) or issecretvalue(on)) then error("SetTracking: secret argument") end
            local t = stub.tracking[i]
            if not t then return end
            t.active = on == true
            stub.trackingSets = (stub.trackingSets or 0) + 1
            stub.FireEvent("MINIMAP_UPDATE_TRACKING")
        end,
        GetTrackingInfo = function(i)
            if issecretvalue and issecretvalue(i) then error("GetTrackingInfo: secret argument") end
            local t = stub.tracking[i]
            if not t then return nil end
            return { name = t.name or "", texture = t.texture or 0, active = t.active == true,
                     type = t.type or "spell", subType = -1, spellID = t.spellID }
        end,
    }
    -- stub.instanceID = the instance's map id (30 Alterac Valley, 529 Arathi Basin).
    stub.instanceID = nil
    _G.GetInstanceInfo = function()
        local k = stub.instance or "none"
        return "Here", k, stub.difficulty or 0, "", 5, 0, false, k == "none" and 0 or (stub.instanceID or 1), 0, nil, false
    end
    -- A map's points of interest (battleground bases): stub.areaPois[uiMapID] =
    -- { [poiID] = { name, textureIndex, x, y, secondsLeft } }. stub.SetPoi changes
    -- one and fires AREA_POIS_UPDATED, as the game does when a base changes hands.
    stub.areaPois = {}
    local function noSecret(fn, ...)
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            if issecretvalue and issecretvalue(v) then error(fn .. ": secret argument", 3) end
        end
    end
    _G.C_AreaPoiInfo = {
        GetAreaPOIForMap = function(map)
            noSecret("GetAreaPOIForMap", map)
            local ids = {}
            for id in pairs(stub.areaPois[map] or {}) do ids[#ids + 1] = id end
            table.sort(ids)
            return ids
        end,
        GetAreaPOIInfo = function(map, id)
            noSecret("GetAreaPOIInfo", map, id)
            local p = (stub.areaPois[map] or {})[id]
            if not p then return nil end
            local pos = { x = p.x or 0, y = p.y or 0 }
            function pos:GetXY() return self.x, self.y end
            return { areaPoiID = id, position = pos, name = p.name, textureIndex = p.textureIndex,
                     atlasName = p.atlasName, isPrimaryMapForPOI = true }
        end,
        GetAreaPOISecondsLeft = function(id)
            noSecret("GetAreaPOISecondsLeft", id)
            for _, pois in pairs(stub.areaPois) do
                if pois[id] then return pois[id].secondsLeft end
            end
            return nil
        end,
    }
    function stub.SetPoi(map, id, fields, quiet)
        stub.areaPois[map] = stub.areaPois[map] or {}
        local p = stub.areaPois[map][id] or {}
        for k, v in pairs(fields) do p[k] = v end
        stub.areaPois[map][id] = p
        if not quiet then stub.FireEvent("AREA_POIS_UPDATED") end
    end
    -- The game's top-center widgets: stub.widgets[widgetID] = the visualization info.
    stub.widgets = {}
    _G.C_UIWidgetManager = {
        GetDoubleStatusBarWidgetVisualizationInfo = function(id)
            noSecret("GetDoubleStatusBarWidgetVisualizationInfo", id)
            return stub.widgets[id]
        end,
    }
    stub.auras, stub.weaponEnchants, stub.auraReadsThrow = {}, {}, false
    stub.flying, stub.taxi, stub.vehicle = nil, nil, nil
    stub.vehicleFrame, stub.vehicleHidesPet = nil, nil
    if stub.bagSaved then -- put back what stub.BagReads replaced
        local b = stub.bagSaved
        C_Item.GetItemCount, C_Item.GetItemSpell, _G.GetInventoryItemID, C_Item.GetItemInfoInstant = b[1], b[2], b[3], b[4]
        local c = b.container
        if c then _G.C_Container, C_Item.GetItemInfo, C_Item.GetItemCooldown, C_Item.IsItemDataCachedByID = c[1], c[2], c[3], c[4] end
        stub.bagSaved = nil
    end
    stub.cursorPos = { 0, 0 }
    stub.SetTime(1700000000, 1000.0)
    _G.GetTime = function() return upClock end   -- a test may have swapped it for its own
    _G.StaticPopupDialogs = {}
    _G.StaticPopup_Show = function(which, text, _, data) stub.popup = { which = which, text = text, data = data } end
    for _, name in ipairs(stub.RESET_GLOBALS) do _G[name] = nil end   -- the addon's own saved variables and globals
    _G.SlashCmdList, _G.UISpecialFrames = {}, {}
    _G.EditModeManagerFrame = nil
    _G.GameMenuFrame = nil
    -- The game's rule (UIParentPanelManager.lua) checks CheckProtectedFunctionsAllowed,
    -- so from addon code in combat it does nothing. The game's own code may.
    _G.HideUIPanel = function(f)
        if stub.combat and (stub.inSecure or 0) == 0 then return end
        if type(f) == "table" and f.Hide then f:Hide() end
    end
    _G.UIParent = stub.MakeUIParent()
    stub.SetScreen(1920, 1080, 1)
    for _, n in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame" }) do
        local f = new("Frame", n, _G.UIParent)
        f.__protected = true
        f:RegisterEvent("UNIT_HEALTH")
    end
    for _, n in ipairs({ "PlayerCastingBarFrame", "PetCastingBarFrame" }) do
        local f = new("StatusBar", n, _G.UIParent)
        function f:SetUnit(u) self.__castUnit = u; self.__setUnitCalled = true end
        f:RegisterEvent("UNIT_SPELLCAST_START")
    end
    -- The player cast bar the profession window borrows while you craft
    -- (CastingBarFrame.lua, OverlayPlayerCastingBarMixin): it stands in for
    -- PlayerCastingBarFrame over the given frame and shows on the next player
    -- cast its own events hear.
    local overlay = new("StatusBar", "OverlayPlayerCastingBarFrame", _G.UIParent)
    overlay:Hide()
    function overlay:SetUnit(u) self.__castUnit = u; self.__setUnitCalled = true end
    overlay:RegisterEvent("UNIT_SPELLCAST_START")
    overlay:SetScript("OnEvent", function(self, _, unit)
        if unit == "player" and self.showCastbar then self:Show() end
    end)
    function overlay:StartReplacingPlayerBarAt(parent)
        _G.PlayerCastingBarFrame.showCastbar = false
        self:SetParent(parent)
        self:SetFrameStrata("HIGH")
        self.showCastbar = true
    end
    function overlay:EndReplacingPlayerBar()
        self.showCastbar = false
        self:Hide()
        self:SetParent(_G.UIParent)
        _G.PlayerCastingBarFrame.showCastbar = true
    end
    -- The swing timer API: speeds and the target's reach set by hand, the spells
    -- queued for the next swing, and the game's own swing bars.
    stub.swing = { speeds = { 2.6, 0, 0 }, inRange = {}, checks = {}, current = {},
                   names = { [78] = "Heroic Strike", [845] = "Cleave", [6807] = "Maul" } }
    _G.C_SwingTimer = {
        EnableRangeCheck = function(t, on) stub.swing.checks[t] = on end,
        IsTargetWithinSwingRange = function(t) return stub.swing.inRange[t] end,
    }
    _G.UnitAttackSpeed = function() local s = stub.swing.speeds; return s[1], s[2], s[3] end
    _G.C_Spell = _G.C_Spell or {}
    C_Spell.GetSpellName = function(id)
        return stub.swing.names[id] or (stub.spells and stub.spells[id] and stub.spells[id].name)
    end
    C_Spell.IsCurrentSpell = function(name) return stub.swing.current[name] == true end
    C_Spell.GetSpellPowerCost = function(id) return stub.spellCosts and stub.spellCosts[id] end
    for _, n in ipairs({ "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame" }) do
        new("Frame", n, _G.UIParent)
    end
    stub.marks = setmetatable({}, { __mode = "k" })
    if stub.realMethods == nil then
        local WidgetAPI = require("widget_api")
        WidgetAPI.Reset()
        if WidgetAPI.Load() > 0 then
            stub.realMethods = WidgetAPI.names
            -- SetCooldown keeps its own model since the game's cooldowns may take secrets.
            WidgetAPI.refusesSecrets.SetCooldown = nil
            stub.refusesSecrets = WidgetAPI.refusesSecrets
        end
    end
    stub.DamageMeter()
    -- Which client this is: Blizzard_ProjectConstants (Camelot) and the toc number.
    _G.WOW_PROJECT_MAINLINE, _G.WOW_PROJECT_ID, _G.WOW_PROJECT_CAMELOT = nil, 18, 18
    _G.GetBuildInfo = function() return "1.60.1", "71619", "Dec 9 2026", 16001 end
    if stub.game == "retail" then stub.RetailWorld() end
    stub.WrapSecrets()
end

-- Which game the fake game is: "forever" (the default) or "retail". Each has its
-- own copy of the game's code and API docs (tests/blizzard/, tests/blizzard_retail/),
-- so the event list, the secret flags and the widget methods are that game's.
-- stub.Load({ game = "retail" }) picks it; a plain stub.Load() is Forever again.
stub.game = "forever"
local GAME_DIRS = { forever = "tests/blizzard/", retail = "tests/blizzard_retail/" }
local gameDocs = {}
function stub.SetGame(game)
    game = game or "forever"
    assert(GAME_DIRS[game], "stub.SetGame: no such game " .. tostring(game))
    if game == stub.game then return end
    local have = io.open(GAME_DIRS[game] .. "FILES.txt", "r")
    if have then have:close() else
        error(GAME_DIRS[game] .. " is missing: run `py tools/fetch_blizzard.py --game " .. game .. "` once on this PC", 2)
    end
    gameDocs[stub.game] = { stub.realMethods, stub.refusesSecrets, stub.secretApi, stub.secretEvents,
                            stub.docEvents, stub.secretNested, stub.secretStructs }
    -- What only retail has goes when the fake game is Forever again.
    if stub.game == "retail" then
        for _, name in ipairs(stub.RETAIL_GLOBALS) do _G[name] = nil end
    end
    stub.game = game
    Blizz.DIR = GAME_DIRS[game]
    stub.UnwrapSecrets()
    local d = gameDocs[game] or {}
    stub.realMethods, stub.refusesSecrets, stub.secretApi, stub.secretEvents,
        stub.docEvents, stub.secretNested, stub.secretStructs = d[1], d[2], d[3], d[4], d[5], d[6], d[7]
end

-- What retail's client is and isn't, each from its own code (Gethe/wow-ui-source, live).
stub.RETAIL_GLOBALS = { "GetRealmName", "GetNormalizedRealmName", "FOREIGN_SERVER_LABEL", "LE_REALM_RELATION_SAME",
                        "LE_REALM_RELATION_COALESCED", "LE_REALM_RELATION_VIRTUAL", "UnitRealmRelationship" }
function stub.RetailWorld()
    -- Blizzard_FrameXMLBase Constants.lua. WOW_PROJECT_CAMELOT exists only where the
    -- camelot game type is loaded (GlueParent.lua:193).
    _G.WOW_PROJECT_MAINLINE, _G.WOW_PROJECT_ID, _G.WOW_PROJECT_CAMELOT = 1, 1, nil
    _G.GetBuildInfo = function() return "12.1.7", "71586", "Dec 9 2026", 120107 end
    -- Realms. Another realm's player shows with FOREIGN_SERVER_LABEL unless the two
    -- realms are joined (Blizzard_FrameXMLUtil NameUtil.FormatUnitNameForDisplay).
    _G.GetRealmName = function() return stub.playerRealm end
    _G.GetNormalizedRealmName = function() return (string.gsub(stub.playerRealm, "[%s%-']", "")) end
    _G.FOREIGN_SERVER_LABEL = " (*)"
    _G.LE_REALM_RELATION_SAME, _G.LE_REALM_RELATION_COALESCED, _G.LE_REALM_RELATION_VIRTUAL = 1, 2, 3
    _G.UnitRealmRelationship = function(u)
        local x = stub.units[u]
        if not (x and x.realm) then return _G.LE_REALM_RELATION_SAME end
        return x.joinedRealm and _G.LE_REALM_RELATION_VIRTUAL or _G.LE_REALM_RELATION_COALESCED
    end
    -- No swing timer API, events or bars: C_SwingTimer is Forever's own.
    _G.C_SwingTimer = nil
    for _, n in ipairs({ "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame" }) do
        _G[n] = nil
    end
end

-- The game's damage meter (C_DamageMeter) and death recap (C_DeathRecap), as
-- their docs describe them (tests/blizzard/api/DamageMeter*Documentation,
-- DeathRecapDocumentation). The recap's event fields follow Blizzard_DeathRecap:
-- newest first, the killing blow first. A test fills stub.meter:
--   sources   a list for every type, or [Enum.DamageMeterType.X] = list
--             each; fightSources[sessionID] the same for an earlier fight
--   fights    GetAvailableCombatSessions' list, oldest first
--   durations [sessionType] = seconds
--   spells    a source's combatSpells; recaps[id] = { events, maxHealth }
--   gone      a sessionID the game no longer has
-- and reads asked / askedSource / reset. Getters the docs mark SecretWhenInCombat
-- return secrets in a fight (stub.WrapSecrets), down into each source and spell
-- by their own NeverSecret flags.
function stub.DamageMeter()
    Enum.DamageMeterType = { DamageDone = 0, Dps = 1, HealingDone = 2, Hps = 3, Absorbs = 4, Interrupts = 5,
                             Dispels = 6, DamageTaken = 7, AvoidableDamageTaken = 8, Deaths = 9, EnemyDamageTaken = 10 }
    Enum.DamageMeterSessionType = { Overall = 0, Current = 1, Expired = 2 }
    -- A new list of fights is an event the game sends (when a session starts or
    -- a reset clears them), so setting stub.meter.fights fires it.
    local data = {}
    stub.meter = setmetatable({}, {
        __index = data,
        __newindex = function(_, k, v)
            data[k] = v
            if k == "fights" and stub.FireEvent then
                pcall(stub.FireEvent, "DAMAGE_METER_COMBAT_SESSION_UPDATED", 0, 0)
            end
        end,
    })
    -- One list for every type (its first entry is a source), or one per type,
    -- keyed by the type's value. Dps is 1, so key 1 holds a list.
    local function listFor(sources, kind)
        if type(sources) ~= "table" then return {} end
        local first = sources[1]
        if type(first) == "table" and next(first) ~= nil and first[1] == nil then return sources end
        return sources[kind] or sources.all or {}
    end
    -- A fresh copy each call, as the game hands out new tables.
    local function session(list, duration)
        local out, total, top = {}, 0, 0
        for i, s in ipairs(list) do
            local c = {}
            for k, v in pairs(s) do c[k] = v end
            -- Seen in game: secret even out of a fight, though the docs
            -- mark it NeverSecret.
            if type(c.specIconID) == "number" and not stub.plainSecrets then c.specIconID = stub.Secret(c.specIconID) end
            out[i] = c
            local a = type(s.totalAmount) == "number" and s.totalAmount or 0
            total = total + a
            if a > top then top = a end
        end
        return { combatSources = out, totalAmount = stub.meter.total or total, maxAmount = top,
                 durationSeconds = duration }
    end
    local function spells()
        local out, total, top = {}, 0, 0
        for i, s in ipairs(stub.meter.spells or {}) do
            local c = {}
            for k, v in pairs(s) do c[k] = v end
            out[i] = c
            local a = type(s.totalAmount) == "number" and s.totalAmount or 0
            total = total + a
            if a > top then top = a end
        end
        return { combatSpells = out, totalAmount = total, maxAmount = top }
    end
    _G.C_DamageMeter = {
        IsDamageMeterAvailable = function() return true, "" end,
        GetCombatSessionFromType = function(sessionType, kind)
            stub.meter.asked = { sessionType, kind }
            local d = stub.meter.durations and stub.meter.durations[sessionType]
            return session(listFor(stub.meter.sources, kind), d)
        end,
        GetCombatSessionFromID = function(id, kind)
            stub.meter.asked = { "id", id, kind }
            if id == stub.meter.gone then return nil end
            local per = stub.meter.fightSources and stub.meter.fightSources[id]
            local duration
            for _, f in ipairs(stub.meter.fights or {}) do
                if f.sessionID == id then duration = f.durationSeconds end
            end
            return session(listFor(per or stub.meter.sources, kind), duration)
        end,
        GetCombatSessionSourceFromType = function(sessionType, kind, guid, creature)
            stub.meter.askedSource = { sessionType, kind, guid, creature }
            return spells()
        end,
        GetCombatSessionSourceFromID = function(id, kind, guid, creature)
            stub.meter.askedSource = { "id", id, kind, guid }
            return spells()
        end,
        -- Oldest first, as the game lists them.
        GetAvailableCombatSessions = function() return stub.meter.fights or {} end,
        GetSessionDurationSeconds = function(sessionType)
            return stub.meter.durations and stub.meter.durations[sessionType]
        end,
        ResetAllCombatSessions = function() stub.meter.reset = true end,
    }
    local function recap(id) return stub.meter.recaps and stub.meter.recaps[id] end
    _G.C_DeathRecap = {
        HasRecapEvents = function(id) return recap(id) ~= nil end,
        GetRecapEvents = function(id) local r = recap(id); return r and r.events or {} end,
        GetRecapMaxHealth = function(id) local r = recap(id); return r and r.maxHealth or 0 end,
        GetRecapLink = function() return "" end,
    }
end

-- The game's equipment sets (C_EquipmentSet, EquipmentSetDocumentation), for a
-- test that asks for them: stub.EquipmentSets{ { id, name, icon, worn, lost } }.
-- EquipmentManager_EquipSet is the game's own (Mainline/EquipmentManager.lua).
-- The game won't swap gear in a fight: a swap asked for then is counted in
-- stub.equipSets.refused and nothing changes. Out of a fight the set goes on
-- (only it worn) and the game's events follow. stub.equipSets.used lists each.
function stub.EquipmentSets(sets)
    local state = { sets = sets or {}, used = {}, refused = 0 }
    stub.equipSets = state
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        _G.C_EquipmentSet, _G.EquipmentManager_EquipSet, stub.equipSets = nil, nil, nil
    end
    local function find(id)
        for _, s in ipairs(state.sets) do if s.id == id then return s end end
    end
    _G.C_EquipmentSet = {
        GetEquipmentSetIDs = function()
            local ids = {}
            for i, s in ipairs(state.sets) do ids[i] = s.id end
            return ids
        end,
        GetNumEquipmentSets = function() return #state.sets end,
        GetEquipmentSetInfo = function(id)
            local s = find(id)
            if s then return s.name, s.icon or 134400, s.id, s.worn == true, 10, s.worn and 10 or 0, 0, s.lost or 0, 0 end
        end,
        EquipmentSetContainsLockedItems = function() return false end,
        UseEquipmentSet = function(id)
            local s = find(id)
            if not s then return false end
            if stub.combat then
                state.refused = state.refused + 1
                return false
            end
            for _, o in ipairs(state.sets) do o.worn = (o == s) end
            state.used[#state.used + 1] = id
            stub.FireEvent("PLAYER_EQUIPMENT_CHANGED", 5, false)
            stub.FireEvent("EQUIPMENT_SWAP_FINISHED", true, id)
            return true
        end,
    }
    _G.EquipmentManager_EquipSet = function(setID)
        if C_EquipmentSet.EquipmentSetContainsLockedItems(setID) or UnitCastingInfo("player") then
            if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(ERR_CLIENT_LOCKED_OUT, 1.0, 0.1, 0.1, 1.0) end
            return
        end
        C_EquipmentSet.UseEquipmentSet(setID)
    end
    return state
end

-- Every faked client function the game's docs mark secret (tests/secret_api.lua)
-- returns secrets while its condition holds: "restricted" in combat or under any
-- restriction except chat, "identity" in a PvP match or restricted map,
-- "combat", "chat". stub.plainSecrets = true turns it off for one test.
local secretWrapped = setmetatable({}, { __mode = "k" })
-- Identity: only an enemy unit's (stub.units[unit].enemy, or a hostile reaction),
-- since the client hides enemy players' class and name in a match.
local function secretWhen(when, unit, mob)
    if stub.plainSecrets then return false end
    -- The game's own code is untainted and reads everything plain.
    if (stub.inGame or 0) > 0 then return false end
    if when == "always" then return true end
    local R = Enum.AddOnRestrictionType
    if when == "combat" then return stub.combat == true end
    if when == "chat" then return stub.restrictions[R.Chat] == true end
    if when == "threatValues" or when == "threatState" then return stub.ThreatSecret(when, unit, mob) end
    if when == "identity" then
        if not (stub.restrictions[R.PvPMatch] or stub.restrictions[R.Map]) then return false end
        local u = type(unit) == "string" and stub.units[unit]
        -- identityHidden: the client hides some friendly units too, like companion pets.
        return type(u) == "table" and (u.enemy == true or u.identityHidden == true or (type(u.reaction) == "number" and u.reaction <= 3))
    end
    -- SecretWhenUnitSpellCastRestricted (game docs): only when the unit isn't
    -- the player or their pet.
    if when == "spellcast" then
        if unit == "player" or unit == "pet" then return false end
        return stub.AurasRestricted()
    end
    return stub.AurasRestricted()
end
-- Threat. Under restrictions (combat or any addon restriction) the numbers
-- (UnitDetailedThreatSituation, UnitThreatPercentageOfLead) are secret against a
-- boss (stub.units[mob].boss). The state (UnitThreatSituation) stays plain for
-- you, your pet and your group. C_Secrets' predicates answer the same.
local GROUP_TOKEN = { player = true, pet = true }
local function groupToken(u)
    return type(u) == "string" and (GROUP_TOKEN[u] or u:match("^party%d$") or u:match("^raid%d+$") or u:match("^partypet%d$")) and true or false
end
function stub.ThreatSecret(when, unit, mob)
    if stub.plainSecrets or not stub.AurasRestricted() then return false end
    if when == "threatValues" then
        local m = type(mob) == "string" and stub.units[mob]
        return type(m) == "table" and m.boss == true
    end
    return not groupToken(unit)
end
local secretValue
-- A field holding another of the docs' structures (a session's sources, a
-- source's spells) has its own fields go secret by that structure's flags.
local function secretNested(x, n)
    local keep = stub.secretStructs and stub.secretStructs[n.struct] or {}
    if not n.list then return secretValue(x, keep, n.struct) end
    local out = {}
    for i, e in pairs(x) do out[i] = type(e) == "table" and secretValue(e, keep, n.struct) or e end
    return out
end
secretValue = function(v, keep, struct)
    if v == nil or isSecret(v) then return v end
    if type(v) ~= "table" then return stub.Secret(v) end
    if getmetatable(v) == WidgetMT then return v end
    local nested = struct and stub.secretNested and stub.secretNested[struct]
    local out = {}
    -- Data fields go secret; methods (a duration object's) stay callable.
    for k, x in pairs(v) do
        local n = nested and nested[k]
        if n and type(x) == "table" then
            out[k] = secretNested(x, n)
        elseif keep[k] or type(x) == "table" or type(x) == "function" then
            out[k] = x   -- a plain false stays false, so no and/or here
        else
            out[k] = stub.Secret(x)
        end
    end
    return setmetatable(out, getmetatable(v))
end
local function packed(...) return select("#", ...), { ... } end
-- An event's payload (stub.FireEvent). Identity events (UNIT_DIED, PARTY_KILL)
-- carry GUIDs rather than a unit to ask about, so any PvP match or restricted map counts.
function stub.PayloadSecret(spec, unit)
    if spec.when == "identity" then
        if stub.plainSecrets then return false end
        local R = Enum.AddOnRestrictionType
        return (stub.restrictions[R.PvPMatch] or stub.restrictions[R.Map]) == true
    end
    return secretWhen(spec.when, unit)
end
local NO_KEEP = {}
function stub.SecretPayload(spec, ...)
    local n, out = packed(...)
    for i = 1, n do
        if not spec.plain[i] and (not spec.only or spec.only[i]) then
            local struct = spec.structs and spec.structs[i]
            out[i] = secretValue(out[i], struct and stub.secretStructs and stub.secretStructs[struct] or NO_KEEP, struct)
        end
    end
    return n, out
end
local function secretAll(info, n, out)
    for i = 1, n do
        if not info.plain[i] then out[i] = secretValue(out[i], info.keep, info.struct) end
    end
    return unpack(out, 1, n)
end
function stub.WrapSecrets()
    if stub.secretApi == nil then
        local SecretAPI = require("secret_api")
        SecretAPI.Reset()
        stub.secretApi = SecretAPI.Load() > 0 and SecretAPI.functions or false
        stub.secretEvents = stub.secretApi and SecretAPI.events or nil
        stub.docEvents = stub.secretApi and SecretAPI.allEvents or nil
        -- Not in the docs, but the game's own Plunderstorm page registers it (Blizzard_MatchmakingQueueDisplay.lua).
        if stub.docEvents then stub.docEvents.CLIENT_FEATURE_STATUS_CHANGED = true end
        stub.secretNested, stub.secretStructs = SecretAPI.nested, SecretAPI.structs
    end
    if not stub.secretApi then return end
    for name, info in pairs(stub.secretApi) do
        local ns, fname = string.match(name, "^(.-)%.?([^%.]+)$")
        local owner = (ns ~= "" and _G[ns]) or (ns == "" and _G) or nil
        local orig = type(owner) == "table" and rawget(owner, fname)
        if type(orig) == "function" and not secretWrapped[orig] then
            local wrapped = function(...)
                if secretWhen(info.when, ...) then return secretAll(info, packed(orig(...))) end
                return orig(...)
            end
            secretWrapped[wrapped] = { owner, fname, orig }
            owner[fname] = wrapped
        end
    end
end
-- Takes every wrapper still in place off again: another game's docs mark other
-- functions secret, and a function made once at file load would keep the old flags.
function stub.UnwrapSecrets()
    for wrapped, at in pairs(secretWrapped) do
        if rawget(at[1], at[2]) == wrapped then at[1][at[2]] = at[3] end
        secretWrapped[wrapped] = nil
    end
end

stub.CORE_FILES = { "Locales/Locales.lua", "Locales/ruRU.lua", "Locales/zhCN.lua", "Locales/zhTW.lua", "Locales/koKR.lua", "Locales/frFR.lua", "Locales/esES.lua", "Locales/deDE.lua", "Locales/ptBR.lua", "Core.lua", "DB.lua", "Pixel.lua", "Style.lua", "ShellGlow.lua", "Palette.lua", "Tips.lua", "ItemStats.lua", "GameFonts.lua", "DamageText.lua", "Motion.lua", "Sound.lua", "Pad.lua", "PadInvite.lua", "Media.lua", "Health.lua", "Weapons.lua", "Threat.lua", "Specs.lua", "Interrupt.lua", "CastTarget.lua", "Defensives.lua", "Dodges.lua", "Spots.lua", "Dots.lua", "DotsDraw.lua", "PrivateAuras.lua", "Taint.lua", "Watchdog.lua", "BugReport.lua", "PlateReport.lua", "WorldWatch.lua", "Gradients.lua", "ResourceKinds.lua", "BarFx.lua", "BarFxStyles.lua", "BarFxWave.lua", "BarFxSoft.lua", "BarFxDaybreak.lua", "BarFxPlugin.lua", "Movers.lua", "Fade.lua", "FadeUpgrade.lua", "EditMode.lua", "EditModeBase.lua", "GameMovers.lua", "PTRButton.lua", "QuestieAside.lua", "PrettyAside.lua", "OpenMap.lua", "CombatText/Kinds.lua", "CombatText/Lines.lua", "CombatText/Feed.lua", "CombatText/Page.lua", "BossTimeline.lua", "BossWarnings.lua", "Options/Registry.lua", "Options/Groups.lua", "Options/Theme.lua",
                    "Options/Widgets.lua", "Options/SampleStrip.lua", "Options/Nav.lua", "Options/Results.lua", "Options/Panel.lua", "Options/Home.lua", "Options/BossPage.lua", "GameMenu.lua", "Installer.lua", "InstallerDraft.lua", "InstallerPages.lua", "InstallerCards.lua", "InstallerScreen.lua", "InstallerUI.lua", "InstallerChrome.lua", "InstallerSteps.lua", "InstallerPlugins.lua", "InstallerLooks.lua", "InstallerDuel.lua", "Welcome.lua", "Clashes.lua", "Profiles.lua", "Special.lua", "Alts.lua", "Plugins.lua", "API.lua", "Donators.lua", "PatchNotes.lua", "PatchNotesUI.lua", "TestBox.lua", "Windows/Feel.lua", "Windows/Frame.lua", "Windows/Room.lua", "Windows/Follow.lua", "Windows/Swap.lua", "Windows/Parts.lua", "Windows/Side.lua", "Windows/Keys.lua", "Windows/Cast.lua", "Tour.lua" }
stub.BUFFS_FILES = { "Core.lua", "Categories.lua", "Data.lua", "DataRetail.lua", "Classify.lua", "Auras.lua", "Spells.lua", "Layout.lua",
                     "Scan.lua", "Preview.lua", "Widgets.lua", "Bar.lua", "Feel.lua", "DebuffBar.lua", "Private.lua", "PreviewBar.lua", "ReminderData.lua", "ReminderDataRetail.lua", "ReminderRow.lua", "Reminder.lua", "ReminderSelf.lua", "ReminderRetail.lua", "ReminderItems.lua", "ReminderPicker.lua", "EdgeEditor.lua", "Commands.lua",
                     "Options.lua", "Module.lua" }
stub.QUESTS_FILES = { "Blizzard.lua", "Defaults.lua", "Data.lua", "Layout.lua", "Look.lua", "Rows.lua", "Animate.lua",
                      "Items.lua", "Clicks.lua", "Details.lua", "Scenario.lua", "Sections.lua", "Journal.lua", "Scroll.lua", "Tracker.lua", "Progress.lua", "Nav.lua", "Spots.lua", "Route.lua", "Arrow.lua", "QuestieBridge.lua", "Gather.lua", "Voice.lua", "Choice.lua", "GiverTips.lua", "Options.lua", "Module.lua" }
stub.CHARACTER_FILES = { "Defaults.lua", "Colors.lua", "Gear.lua", "GearInfo.lua", "Week.lua", "Stats.lua", "StatText.lua", "Breakpoints.lua", "Window.lua", "Follow.lua", "Slots.lua", "GearRow.lua",
                         "Model.lua", "Pages/Character.lua", "Pages/Pet.lua", "Menus.lua", "Sets.lua", "StatColumn.lua", "Sidebar.lua", "Titles.lua", "SetList.lua",
                         "List.lua", "Pages/Reputation.lua",
                         "Pages/Skills.lua", "Pages/PvP.lua", "Pages/Statistics.lua", "Pages/Currency.lua",
                         "Options.lua", "Module.lua" }
stub.NPC_FILES = { "Defaults.lua", "Data.lua", "Shop.lua", "Train.lua", "Window.lua", "Scene.lua", "Popups.lua", "Repair.lua", "Options.lua", "Module.lua" }
stub.BOOK_FILES = { "Defaults.lua", "TalentData.lua", "RetailTrees.lua", "Arrows.lua", "Spend.lua", "Talents.lua", "RetailPage.lua", "Hero.lua", "Specs.lua", "PvpTalents.lua", "LoadoutString.lua", "Builds.lua", "Loadouts.lua", "SpellData.lua", "RetailSpells.lua", "Cast.lua", "Spells.lua", "Groups.lua", "Training.lua", "Fight.lua", "Window.lua", "Options.lua", "Module.lua" }
stub.INSPECT_FILES = { "Defaults.lua", "Model.lua", "Gear.lua", "RetailTalents.lua", "Talents.lua", "Pvp.lua", "GuildCard.lua", "Stats.lua", "StatsPanel.lua", "Window.lua", "Options.lua", "Module.lua" }
stub.CRAFT_FILES = { "Defaults.lua", "SkillUps.lua", "Data.lua", "Profit.lua", "Share.lua", "Spells.lua", "List.lua", "Recipe.lua", "Make.lua", "View.lua", "Key.lua", "Track.lua", "Window.lua", "Swap.lua", "Options.lua", "Module.lua" }
stub.LFG_FILES = { "Defaults.lua", "Data.lua", "Lookup.lua", "Names.lua", "Say.lua", "Order.lua", "Filters.lua", "Rows.lua", "Panel.lua", "Browse.lua", "Listing.lua", "Who.lua", "Whispers.lua", "Window.lua", "Options.lua", "Retail/Data.lua", "Retail/Rail.lua", "Retail/Window.lua", "Retail/Queue.lua", "Retail/Roles.lua", "Retail/Card.lua", "Retail/Moment.lua", "Retail/Dungeons.lua", "Retail/Raid.lua", "Retail/Groups.lua", "Retail/Search.lua", "Retail/Post.lua", "Retail/Filter.lua", "Retail/RaiderIO.lua", "Retail/Apply.lua", "Retail/Find.lua", "Retail/Form.lua", "Retail/Applicants.lua", "Retail/Press.lua", "Retail/PvpInfo.lua", "Retail/Pvp.lua", "Retail/Rated.lua", "Retail/Plunder.lua", "Retail/Master.lua", "Retail/Keys.lua", "Retail/Talks.lua", "Retail/Seek.lua", "Module.lua" }
stub.MAIL_FILES = { "Defaults.lua", "Ledger.lua", "Inbox.lua", "Send.lua", "LedgerPage.lua", "Window.lua", "Options.lua", "Module.lua" }
stub.SOCIAL_FILES = { "Defaults.lua", "Data.lua", "Detail.lua", "Filter.lua", "Friends.lua", "Allies.lua", "Requests.lua", "Raid.lua", "QuickJoin.lua", "Recruit.lua", "Window.lua", "Options.lua", "Module.lua" }
stub.GUILD_FILES = { "Defaults.lua", "Data.lua", "Window.lua", "Clubs.lua", "Menus.lua", "Card.lua", "Roster.lua", "Chat.lua", "Info.lua", "News.lua", "Options.lua", "Module.lua" }
stub.ACHIEVEMENTS_FILES = { "Defaults.lua", "Data.lua", "Scan.lua", "Rows.lua", "Detail.lua", "Categories.lua", "Overview.lua", "View.lua", "Stats.lua", "Window.lua", "Options.lua", "Module.lua" }
stub.LEGACY_FILES = { "Defaults.lua", "Data.lua", "Progress.lua", "Challenges.lua", "Trees.lua", "Window.lua", "Options.lua", "Module.lua" }
stub.PROCS_FILES = { "Defaults.lua", "Data.lua", "DataRetail.lua", "Alerts.lua", "Flares.lua", "Engine.lua", "Game.lua", "Sample.lua", "Options.lua", "Module.lua" }
stub.MODULE_DIR = "DaylightUI_UnitFrames/"
stub.ACTIONBARS_FILES = { "Defaults.lua", "Shape.lua", "Skin.lua", "Hide.lua", "Menus.lua", "Totems.lua", "Park.lua", "Paging.lua", "Buttons.lua", "Ping.lua", "RankUp.lua", "Keys.lua", "Flyouts.lua", "Small.lua", "PadSkin.lua", "PadBars.lua", "PadClicks.lua", "PadExtra.lua", "PadHud.lua", "PadWheel.lua", "Bars.lua",
                          "Cooldowns.lua", "BuffBars.lua", "CdmData.lua", "CdmTether.lua", "CdmSpells.lua", "CdmCustom.lua", "CdmEffects.lua", "CdmWindow.lua", "CdmRows.lua", "CdmOwn.lua",
                          "CdmAuras.lua", "CdmBars.lua", "CdmEditor.lua", "CdmCard.lua", "CdmImport.lua", "CdmSwitch.lua", "CdmGuide.lua", "Diag.lua", "Options.lua", "Module.lua" }
stub.MODULE_FILES = { "Skyriding.lua", "Defaults.lua", "UnitFrames.lua", "UnitSpec.lua", "Colors.lua", "CastBar.lua", "Swing.lua", "HealSpells.lua", "AuraLists.lua", "Auras.lua", "AuraGroups.lua", "Indicators.lua", "Texts.lua", "Looks.lua", "Combo.lua", "Happiness.lua", "HealLook.lua", "Blizzard.lua",
                      "GroupParts.lua", "GroupPrivate.lua", "Group.lua", "Raid.lua", "TileInfo.lua", "HealerMana.lua", "PartyPets.lua", "PartyTargets.lua", "PartyCasts.lua", "Party.lua", "Stacks.lua", "Arena.lua", "ArenaParts.lua", "Boss.lua", "Vehicle.lua", "Leader.lua", "Pull.lua", "ClickCast.lua", "ClickBinder.lua", "ClickCastPage.lua", "AuraListsPage.lua", "PowerBar.lua", "FormModel.lua", "DruidBars.lua", "Personal.lua", "Resources.lua", "Arrive.lua", "Moments.lua", "Socket.lua", "Ignite.lua", "Upgrade.lua", "Units.lua", "TestMode.lua", "Sample.lua", "PageSample.lua", "Sweep.lua", "Layers.lua", "SpecBoard.lua", "Options.lua", "ResourceOptions.lua", "Module.lua" }

-- Each file is read and compiled once per run (false = not on disk). Every Load
-- runs the compiled chunk again, which gives fresh locals as a reload does.
local compiled = {}
-- Makes the next Load read every file again. test_hygiene watches loadfile, and in
-- a one-process run an earlier file has already compiled them.
function stub.ForgetCompiled()
    for k in pairs(compiled) do compiled[k] = nil end
end
-- An addon's .toc as the client reads it: { path, locales } per file line, the
-- path from the repo's root. "[AllowLoadTextLocale a, b]" after a file keeps it
-- to those client languages (locales = { a = true, b = true }, else nil). A
-- path into another folder ("..\DaylightUI\Locales\deDE.lua") lands in the
-- repo's root for the core's folder, which is the repo itself. Nil when the
-- addon has no .toc here.
local tocs = {}
function stub.TocFiles(addon)
    if tocs[addon] ~= nil then return tocs[addon] or nil end
    local dir = addon == "DaylightUI" and "" or (addon .. "/")
    local fh = io.open(dir .. addon .. ".toc")
    if not fh then tocs[addon] = false; return nil end
    local out = {}
    for line in fh:lines() do
        line = line:gsub("\r", ""):gsub("\\", "/")
        if not line:find("^%s*#") and line:find("%S") then
            local file = line:match("^%s*(.-)%s*%[") or line:match("^%s*(.-)%s*$")
            local locales
            local allow = line:match("%[[Aa]llow[Ll]oad[Tt]ext[Ll]ocale%s+([^%]]+)%]")
            if allow then
                locales = {}
                for l in allow:gmatch("[%a]+") do locales[l] = true end
            end
            local path = (dir .. file):gsub("^[^/]+/%.%./DaylightUI/", ""):gsub("^[^/]+/%.%./", "")
            out[#out + 1] = { path = path, locales = locales }
        end
    end
    fh:close()
    tocs[addon] = out
    return out
end
-- Whether the client loads this core file in its language: the language files
-- each load only on their own client (DaylightUI.toc).
local coreLocales
local function loadsHere(path)
    if not coreLocales then
        coreLocales = {}
        for _, f in ipairs(stub.TocFiles("DaylightUI") or {}) do
            if f.locales then coreLocales[f.path] = f.locales end
        end
    end
    local only = coreLocales[path]
    return only == nil or only[GetLocale and GetLocale() or "enUS"] == true
end
local function loadFiles(dir, files, addonName, ns, after)
    for _, file in ipairs(files) do
        local path = dir .. file
        local chunk = compiled[path]
        if addonName == "DaylightUI" and not loadsHere(path) then chunk = false end
        if chunk == nil then
            local fh = io.open(path)
            chunk = false
            if fh then
                fh:close()
                local err
                chunk, err = loadfile(path)
                if not chunk then error(err) end
            end
            compiled[path] = chunk
        end
        if chunk then chunk(addonName, ns) end
        if after then after(file) end
    end
end
-- Another addon's tests load their own files the same way (DaylightMogul).
stub.LoadFiles = loadFiles

stub.SKINS_FILES = { "Defaults.lua", "Kit.lua", "Engine.lua", "Packs/NPC.lua", "Packs/Spells.lua", "Packs/Social.lua", "Packs/Collections.lua", "Packs/System.lua", "Packs/Breath.lua", "Packs/LossOfControl.lua", "Packs/Retail.lua", "Packs/TalkingHead.lua", "Rolls/Chat.lua", "Rolls/Data.lua", "Rolls/Card.lua", "Rolls/Sample.lua", "Rolls/Stack.lua", "Rolls/PadList.lua", "Packs/Game/Spellbook.lua", "Packs/Game/Character.lua", "Packs/Game/Npc.lua", "Packs/Game/Inspect.lua", "Packs/Game/Lfg.lua", "Packs/Game/Mail.lua", "Packs/Game/Social.lua", "Packs/Game/Legacy.lua", "Packs/Addons/Ace3.lua", "Packs/Addons/Questie.lua", "Packs/Addons/RXPGuides.lua", "Packs/Addons/ForeverDungeonJournal.lua", "Packs/Addons/NeedRoll.lua", "Packs/Addons/DBM.lua", "Packs/Addons/BigWigs.lua", "Packs/Addons/Attune.lua", "Packs/Addons/OPie.lua", "Packs/Addons/Hekili.lua", "Packs/Addons/PrettyTooltip.lua", "Packs/Addons/Bagnon.lua", "Packs/Addons/Baganator.lua", "Packs/Addons/Spoken.lua", "MapMove.lua", "MapRevealData.lua", "MapReveal.lua", "MapPinsData.lua", "MapPins.lua", "MapLevels.lua", "WindowScale.lua", "WindowMove.lua", "Options.lua", "Module.lua" }

-- Loads the core (and optionally the unit frames module) into fresh namespaces
-- the way the client does, then fires the load events.
function stub.Load(opts)
    opts = opts or {}
    stub.SetGame(opts.game)
    stub.Reset()
    if opts.before then opts.before() end
    local DUI, UF = {}, nil
    -- opts.locale(L, DUI) is a test's own language, put on DUI.L right after
    -- Locales.lua makes it and before any file reads it (tests/test_locale.lua).
    loadFiles("", stub.CORE_FILES, "DaylightUI", DUI, opts.locale and function(file)
        if file == "Locales/Locales.lua" then opts.locale(DUI.L, DUI) end
    end)
    loadFiles("Character/", stub.CHARACTER_FILES, "DaylightUI", DUI)   -- the character window, part of the core
    stub.character = DUI.Char
    loadFiles("Npc/", stub.NPC_FILES, "DaylightUI", DUI)   -- the NPC window, part of the core
    stub.npc = DUI.Npc
    loadFiles("Book/", stub.BOOK_FILES, "DaylightUI", DUI)   -- the spellbook and talents window, part of the core
    stub.book = DUI.Book
    loadFiles("Inspect/", stub.INSPECT_FILES, "DaylightUI", DUI)   -- the inspect window, part of the core
    stub.inspect = DUI.Inspect
    loadFiles("Craft/", stub.CRAFT_FILES, "DaylightUI", DUI)   -- the profession window, part of the core
    stub.craft = DUI.Craft
    loadFiles("Lfg/", stub.LFG_FILES, "DaylightUI", DUI)   -- the group finder window, part of the core
    stub.lfg = DUI.Lfg
    loadFiles("Mail/", stub.MAIL_FILES, "DaylightUI", DUI)   -- the mailbox, part of the core
    stub.mail = DUI.Mail
    loadFiles("Social/", stub.SOCIAL_FILES, "DaylightUI", DUI)   -- the social window, part of the core
    stub.social = DUI.Social
    loadFiles("Guild/", stub.GUILD_FILES, "DaylightUI", DUI)   -- the guild window, part of the core
    stub.guild = DUI.Guild
    loadFiles("Legacy/", stub.LEGACY_FILES, "DaylightUI", DUI)   -- the Legacy window, part of the core
    stub.legacy = DUI.Legacy
    loadFiles("Achievements/", stub.ACHIEVEMENTS_FILES, "DaylightUI", DUI)   -- retail's achievements window, part of the core
    stub.achievements = DUI.Achievements
    stub.FireEvent("ADDON_LOADED", "DaylightUI")
    if opts.module then
        UF = {}
        loadFiles(stub.MODULE_DIR, stub.MODULE_FILES, "DaylightUI_UnitFrames", UF)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_UnitFrames")
    end
    if opts.actionbars then
        local AB = {}
        loadFiles("DaylightUI_ActionBars/", stub.ACTIONBARS_FILES, "DaylightUI_ActionBars", AB)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_ActionBars")
        UF = UF or AB
        stub.actionbars = AB
    end
    if opts.buffs then
        local BL = {}
        loadFiles("DaylightUI_Buffs/", stub.BUFFS_FILES, "DaylightUI_Buffs", BL)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_Buffs")
        stub.buffs = BL
    end
    if opts.skins then
        local SK = {}
        loadFiles("DaylightUI_Skins/", stub.SKINS_FILES, "DaylightUI_Skins", SK)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_Skins")
        stub.skins = SK
    end
    if opts.bags then
        local BG = {}
        loadFiles("DaylightUI_Bags/", { "Defaults.lua", "Saved.lua", "Items.lua", "Search.lua", "Plugins.lua", "ItemTree.lua", "Categories.lua", "Junk.lua", "QuestNeed.lua", "Bags.lua", "Layout.lua", "Stack.lua", "Keep.lua", "Swap.lua", "Window.lua", "Move.lua", "Disenchant.lua", "Guard.lua", "Prep.lua", "Slots.lua", "Bank.lua", "Viewer.lua",
                                        "Currency.lua", "MoneyRoll.lua",
                                        "OpenClose.lua", "Options.lua", "Module.lua" }, "DaylightUI_Bags", BG)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_Bags")
        stub.bags = BG
    end
    if opts.nameplates then
        local NP = {}
        loadFiles("DaylightUI_Nameplates/", { "Defaults.lua", "Body.lua", "Plate.lua", "Minion.lua", "Cast.lua", "Cues.lua", "Combo.lua", "Power.lua", "Range.lua", "Auras.lua", "Manager.lua", "Options.lua", "Sample.lua", "Module.lua" },
            "DaylightUI_Nameplates", NP)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_Nameplates")
        stub.nameplates = NP
    end
    if opts.tooltip then
        local TT = {}
        loadFiles("DaylightUI_Tooltip/", { "Defaults.lua", "Tooltip.lua", "Specs.lua", "Rich/Read.lua", "Rich/Panel.lua", "Rich/Layout.lua", "Rich/Players.lua", "Rich/Items.lua", "Rich/Spells.lua", "Rich/World.lua", "Rich/Foreign.lua", "Rich/Pill.lua", "Rich/Rich.lua", "Rich/Sample.lua", "Ghost.lua", "Options.lua", "Rich/Design.lua", "Module.lua" }, "DaylightUI_Tooltip", TT)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_Tooltip")
        stub.tooltip = TT
    end
    if opts.procs then
        local PR = {}
        loadFiles("DaylightUI_Procs/", stub.PROCS_FILES, "DaylightUI_Procs", PR)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_Procs")
        stub.procs = PR
    end
    if opts.qol then
        local Q = {}
        loadFiles("DaylightUI_QoL/", { "Defaults.lua", "Delete.lua", "Loot.lua", "Trainer.lua", "Quests.lua", "Gossip.lua", "Cinematics.lua", "Tutorials.lua", "AfkFacts.lua", "Afk.lua", "Camera.lua", "Sparkles.lua", "Tracking.lua", "Errors.lua", "ErrorText.lua", "FlightPaths.lua", "FlightPathsRetail.lua", "Flight.lua", "LootFeed.lua", "LevelUp.lua", "ZoneTitle.lua", "RepBanner.lua", "Campfire.lua", "LastLight.lua", "Fishing.lua", "CursorRing.lua", "Battleground.lua", "CombatLog.lua", "TalkingHead.lua", "Keystone.lua", "BattleRes.lua", "Options.lua", "Module.lua" }, "DaylightUI_QoL", Q)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_QoL")
        stub.qol = Q
    end
    if opts.auctionhouse then
        local AH = {}
        loadFiles("DaylightUI_AuctionHouse/", { "Base.lua", "Items.lua", "Market.lua", "Ruleset.lua", "Store.lua", "Vendor.lua", "Rows.lua", "AH.lua", "Bags.lua", "Replicate.lua", "Search.lua", "Browse.lua", "Buy.lua", "Post.lua", "Scan.lua", "Disenchant.lua", "Tooltip.lua", "Options.lua", "ScanBand.lua", "BuyPage.lua", "SellPage.lua", "AuctionsPage.lua", "Window.lua", "Bridge.lua", "Module.lua" }, "DaylightUI_AuctionHouse", AH)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_AuctionHouse")
        stub.auctionhouse = AH
    end
    if opts.chat then
        local CH = {}
        loadFiles("DaylightUI_Chat/", { "Defaults.lua", "Tags.lua", "Levels.lua", "Chat.lua", "Feel.lua", "History.lua", "Copy.lua", "Bubbles.lua", "Links.lua", "LinkTips.lua", "Whisper.lua", "Recall.lua", "Kinds.lua", "Box.lua", "ChatMenu.lua", "Extras.lua", "Tabs.lua", "Filter.lua", "Talk.lua", "Thread.lua", "Convo.lua", "Tiles.lua", "Hub.lua", "Tell.lua", "Options.lua", "Module.lua" }, "DaylightUI_Chat", CH)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_Chat")
        stub.chatModule = CH
    end
    if opts.infopanel then
        local IP = {}
        loadFiles("DaylightUI_InfoPanel/", { "Defaults.lua", "Panel.lua", "XPBar.lua", "XPGain.lua", "XPSource.lua", "XPOrbs.lua", "Rows.lua", "MeterHeader.lua", "Meter.lua", "ThreatView.lua", "ThreatMeter.lua", "DeathLog.lua", "Breakdown.lua", "BreakdownWindow.lua", "Summary.lua", "MeterWindows.lua", "MeterFrame.lua", "Report.lua", "Minimap.lua", "MapTrack.lua", "Drawer.lua", "DataTexts.lua", "TravelData.lua", "Travel.lua", "DataBar.lua", "Broker.lua", "Tracker.lua",
                                             "MeterOptions.lua", "Options.lua", "Module.lua" }, "DaylightUI_InfoPanel", IP)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_InfoPanel")
        stub.infopanel = IP
    end
    if opts.quests then
        local QT = {}
        stub.loadedAddOns["DaylightUI_Quests"] = true
        loadFiles("DaylightUI_Quests/", stub.QUESTS_FILES, "DaylightUI_Quests", QT)
        stub.FireEvent("ADDON_LOADED", "DaylightUI_Quests")
        stub.quests = QT
    end
    -- What's new opens for everyone at login: only a test about it asks for it.
    if DUI.Welcome and not opts.welcome then DUI.Welcome.VERSION = 0 end
    if opts.login ~= false then
        stub.FireEvent("PLAYER_LOGIN")
        -- No PLAYER_ENTERING_WORLD here, so end the fade engine's login phase and
        -- let areas behave as in play (opts.intro keeps it for intro tests).
        if DUI.Fade and not opts.intro then DUI.Fade.SkipIntro() end
    end
    return DUI, UF
end

-- ---------------------------------------------------------------------
-- The shaman's totem sets as the game keeps them (WoW: Forever's classic totem
-- bar): three sets of four totem slots in a block of action slots of their own,
-- C_ActionBar.GetMultiCastBarIndex()'s page (SecureTemplates.lua CalculateAction:
-- ID + (page - 1) * 12, the game's buttons' ID being (set - 1) * 4 + totem slot,
-- MultiCastActionBarFrame.lua). GetMultiCastTotemSpells(slot) lists the totems
-- known for an element, and SetMultiCastSpell(action, spell) puts one in a slot
-- (spell 0 empties it). The game's secure action "multispell" calls it with the
-- button's action and spell, which says it's protected: an addon's own call is
-- refused here, a secure click or the game's code may make it.
-- stub.MultiCast{ barIndex = 12, spells = { [slot] = { ids } } } installs it;
-- stub.multiCast.set[action] = spell records each change.
-- ---------------------------------------------------------------------
stub.ACTIONBARS_FILES_TOTEM_SETS = "TotemSets.lua"
do
    local list = stub.ACTIONBARS_FILES
    local have = false
    for _, f in ipairs(list) do if f == stub.ACTIONBARS_FILES_TOTEM_SETS then have = true end end
    if not have then
        for i, f in ipairs(list) do
            if f == "Bars.lua" then table.insert(list, i, stub.ACTIONBARS_FILES_TOTEM_SETS); break end
        end
    end
end
stub.MULTI_CAST_SUMMON = { 66842, 66843, 66844 }   -- Call of the Elements, Ancestors, Spirits
stub.MULTI_CAST_RECALL = { 36936 }                 -- Totemic Recall
function stub.MultiCast(opts)
    opts = opts or {}
    local mc = { set = {}, barIndex = opts.barIndex, spells = opts.spells }
    if mc.barIndex == nil then mc.barIndex = 12 end
    -- Earth, fire, water, air by slot (FIRE_TOTEM_SLOT = 1, EARTH 2, WATER 3, AIR 4).
    mc.spells = mc.spells or { [1] = { 3599, 8190 }, [2] = { 8071, 2484 }, [3] = { 5394, 5675 }, [4] = { 8512, 10595 } }
    stub.multiCast = mc
    local keep = {}
    local function put(t, k, v)
        keep[#keep + 1] = { t, k, rawget(t, k) }
        t[k] = v
    end
    put(_G, "FIRE_TOTEM_SLOT", 1); put(_G, "EARTH_TOTEM_SLOT", 2); put(_G, "WATER_TOTEM_SLOT", 3); put(_G, "AIR_TOTEM_SLOT", 4)
    put(_G, "SHAMAN_TOTEM_PRIORITIES", { 2, 1, 3, 4 })
    put(_G, "NUM_MULTI_CAST_PAGES", 3); put(_G, "NUM_MULTI_CAST_BUTTONS_PER_PAGE", 4)
    put(_G, "TOTEM_MULTI_CAST_SUMMON_SPELLS", stub.MULTI_CAST_SUMMON)
    put(_G, "TOTEM_MULTI_CAST_RECALL_SPELLS", stub.MULTI_CAST_RECALL)
    put(_G, "MULTI_CAST_TOOLTIP_NO_TOTEM", "No totem")
    _G.C_ActionBar = _G.C_ActionBar or {}
    put(C_ActionBar, "GetMultiCastBarIndex", function() return mc.barIndex end)
    put(_G, "GetMultiCastTotemSpells", function(slot)
        local t = mc.spells[slot]
        if t then return unpack(t) end
    end)
    put(_G, "SetMultiCastSpell", function(action, spell)
        if (stub.inSecure or 0) == 0 and (stub.inGame or 0) == 0 then
            error("ADDON_ACTION_BLOCKED: SetMultiCastSpell from addon code", 2)
        end
        mc.set[action] = spell
        if type(stub.slots) == "table" then
            stub.slots[action] = spell ~= 0 and { texture = "tex" .. spell, spellID = spell } or nil
        end
        stub.FireEvent("ACTIONBAR_SLOT_CHANGED", action)
        stub.FireEvent("UPDATE_MULTI_CAST_ACTIONBAR")
    end)
    _G.Enum = _G.Enum or {}
    put(Enum, "SpellBookSpellBank", Enum.SpellBookSpellBank or { Player = 0, Pet = 1 })
    _G.C_SpellBook = _G.C_SpellBook or {}
    put(C_SpellBook, "IsSpellInSpellBook", function(id) return stub.knownSpells[id] == true end)
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        for i = #keep, 1, -1 do keep[i][1][keep[i][2]] = keep[i][3] end
        stub.multiCast = nil
    end
end
-- SECURE_ACTIONS.multispell, and the secure "useparent-" lookup it reads the
-- action through (SecureButton_GetModifiedAttribute): an attribute the button
-- lacks is read from its parent when "useparent-<name>" is set on it. Runs
-- before the rest of the click, as the client's handler does.
do
    local click = stub.SecureClick
    local function lookup(b, name, suffix)
        for _, key in ipairs({ name .. suffix, "*" .. name .. suffix, name .. "*", "*" .. name .. "*", name }) do
            local v = b:GetAttribute(key)
            if v ~= nil then
                if v == "" then return nil end
                return v
            end
        end
        if b:GetAttribute("useparent-" .. name) or b:GetAttribute("useparent*") then
            local p = b:GetParent()
            if p then return lookup(p, name, suffix) end
        end
    end
    stub.SecureClick = function(b, button, down)
        button = button or "LeftButton"
        local keyDown = b:GetAttribute("useOnKeyDown")
        if keyDown == nil then keyDown = stub.keyDownCVar ~= false end
        local acts = (down == true and keyDown) or (down ~= true and not keyDown)
        local suffix = button == "RightButton" and "2" or "1"
        if acts and lookup(b, "type", suffix) == "multispell" and type(_G.SetMultiCastSpell) == "function" then
            local action, spell = lookup(b, "action", suffix), lookup(b, "spell", suffix)
            if action and spell then
                stub.inSecure = (stub.inSecure or 0) + 1
                local ok, err = pcall(_G.SetMultiCastSpell, tonumber(action) or action, tonumber(spell) or spell)
                stub.inSecure = stub.inSecure - 1
                if not ok then error(err, 0) end
            end
        end
        return click(b, button, down)
    end
end

-- ---------------------------------------------------------------------
-- The raid's pet tiles (DaylightUI_UnitFrames/RaidPets.lua) and the game's pet
-- header, SecureGroupPetHeaderTemplate (SecureGroupHeaders.lua,
-- SecureGroupPetHeader_Update and configureChildren, copied where it matters).
-- A raid lists raidpet1..n for members whose pet exists, a party pet, then
-- partypet1..n (the "pet" only with showPlayer), filtered by the owner's group
-- (groupFilter, all eight when unset), in roster order unless sorted. Buttons
-- come from configureChildren: made, set up by the header's
-- initialConfigFunction snippet (self = the button, run in the header's
-- environment), the header's _initialAttribute-* copied on, then placed and
-- handed their unit. As the client does, a button made in a fight gets no
-- setup at all (see tests/test_group.lua). It updates on GROUP_ROSTER_UPDATE,
-- UNIT_NAME_UPDATE and UNIT_PET while shown, and on any attribute but _ignore.
-- stub.PetHeaders() installs the template (call it in stub.Load's before);
-- stub.secure is set so the visibility driver runs.
-- ---------------------------------------------------------------------
stub.MODULE_FILES_RAID_PETS = "RaidPets.lua"
do
    local list = stub.MODULE_FILES
    local have = false
    for _, f in ipairs(list) do if f == stub.MODULE_FILES_RAID_PETS then have = true end end
    if not have then
        for i, f in ipairs(list) do
            if f == "HealerMana.lua" then table.insert(list, i + 1, stub.MODULE_FILES_RAID_PETS); break end
        end
    end
end
do
    local REL = { TOP = { "BOTTOM", 0, -1 }, BOTTOM = { "TOP", 0, 1 }, LEFT = { "RIGHT", 1, 0 }, RIGHT = { "LEFT", -1, 0 },
                  TOPLEFT = { "BOTTOMRIGHT", 1, -1 }, TOPRIGHT = { "BOTTOMLEFT", -1, -1 },
                  BOTTOMLEFT = { "TOPRIGHT", 1, 1 }, BOTTOMRIGHT = { "TOPLEFT", -1, 1 } }
    local function rel(point)
        local a = REL[string.upper(point or "")]
        if not a then return "CENTER", 0, 0 end
        return a[1], a[2], a[3]
    end
    -- GetGroupHeaderType and GetPetUnit.
    local function petUnits(h)
        local kind, start, stop
        local n = stub.groupSize or 0
        if IsInRaid() and h:GetAttribute("showRaid") then
            kind, start, stop = "RAID", 1, n
        elseif IsInGroup() and h:GetAttribute("showParty") then
            kind, start, stop = "PARTY", h:GetAttribute("showPlayer") and 0 or 1, n - 1
        elseif h:GetAttribute("showSolo") then
            kind, start, stop = "SOLO", 0, n - 1
        end
        local units = {}
        if not kind then return units end
        local filter = {}
        for g in string.gmatch(h:GetAttribute("groupFilter") or "1,2,3,4,5,6,7,8", "[^,]+") do filter[g] = true end
        for i = start, stop do
            local owner = kind == "RAID" and ("raid" .. i) or (i > 0 and ("party" .. i) or "player")
            local pet = kind == "RAID" and ("raidpet" .. i) or (i > 0 and ("partypet" .. i) or "pet")
            local o = stub.units[owner]
            local subgroup = kind == "RAID" and tostring(o and o.subgroup or 1) or "1"
            local class = o and o.class
            if UnitExists(pet) and (o and o.name) and (filter[subgroup] or (class and filter[class])) then
                units[#units + 1] = h:GetAttribute("useOwnerUnit") and owner or pet
            end
        end
        return units
    end
    -- The header's initialConfigFunction, with the few calls Daylight UI's
    -- snippet makes: the header's attributes and frame refs, CallMethod.
    local function runInit(h, b)
        local code = h:GetAttribute("initialConfigFunction")
        if type(code) ~= "string" then return end
        local header = { GetAttribute = function(_, k) return h:GetAttribute(k) end,
                         GetFrameRef = function() return nil end,
                         CallMethod = function(_, m, ...) return h[m](h, ...) end }
        local me = { GetParent = function() return header end,
                     SetWidth = function(_, v) b:SetWidth(v) end, SetHeight = function(_, v) b:SetHeight(v) end,
                     SetAttribute = function(_, k, v) b:SetAttribute(k, v) end,
                     GetAttribute = function(_, k) return b:GetAttribute(k) end, GetName = function() return b:GetName() end }
        local chunk = assert(loadstring(code, "initialConfigFunction"))
        setfenv(chunk, { self = me })
        chunk()
    end
    local function update(h)
        local units = petUnits(h)
        stub.inSecure = (stub.inSecure or 0) + 1
        local ok, err = pcall(function()
            local first = h:GetAttribute("startingIndex") or 1
            local shown = #units - (first - 1)
            local perColumn, columns = h:GetAttribute("unitsPerColumn"), 1
            if perColumn and shown > perColumn then
                columns = math.min(math.ceil(shown / perColumn), h:GetAttribute("maxColumns") or 1)
            else
                perColumn = shown
            end
            local finish = math.min((first - 1) + perColumn * columns, #units)
            shown = finish - (first - 1)
            for i = 1, math.max(1, shown) do
                if not h:GetAttribute("child" .. i) then
                    local b = CreateFrame("Button", h:GetName() .. "UnitButton" .. i, h, h:GetAttribute("template"))
                    h[i] = b
                    if not InCombatLockdown() then   -- the client's bug: no setup in a fight
                        runInit(h, b)
                        local names = h:GetAttribute("_initialAttributeNames")
                        if type(names) == "string" then
                            for n in names:gmatch("[^,]+") do b:SetAttribute(n, h:GetAttribute("_initialAttribute-" .. n)) end
                        end
                    end
                    local ignore = h:GetAttribute("_ignore")
                    h:SetAttribute("_ignore", true)
                    h:SetAttribute("child" .. i, b)
                    h:SetAttribute("_ignore", ignore)
                end
            end
            local point = h:GetAttribute("point") or "TOP"
            local relPoint, xm, ym = rel(point)
            local xOff, yOff = h:GetAttribute("xOffset") or 0, h:GetAttribute("yOffset") or 0
            local colPoint, colRel, cxm, cym
            if columns > 1 then
                colPoint = h:GetAttribute("columnAnchorPoint")
                colRel, cxm, cym = rel(colPoint)
            end
            local spacing = h:GetAttribute("columnSpacing") or 0
            local num, inColumn, prev = 0, 0, h
            for i = first, finish do
                num, inColumn = num + 1, inColumn + 1
                if inColumn > perColumn then inColumn = 1 end
                local b = h:GetAttribute("child" .. num)
                if num == 1 then
                    b:SetPoint(point, prev, point, 0, 0)
                    if colPoint then b:SetPoint(colPoint, prev, colPoint, 0, 0) end
                elseif inColumn == 1 then
                    b:SetPoint(colPoint, h:GetAttribute("child" .. (num - perColumn)), colRel, cxm * spacing, cym * spacing)
                else
                    b:SetPoint(point, prev, relPoint, math.abs(xm) * xOff, math.abs(ym) * yOff)
                end
                b:SetAttribute("unit", units[i])
                b:Show()
                prev = b
            end
            while true do
                num = num + 1
                local b = h:GetAttribute("child" .. num)
                if not b then break end
                b:Hide()
                b:ClearAllPoints()
                b:SetAttribute("unit", nil)
            end
        end)
        stub.inSecure = stub.inSecure - 1
        if not ok then error(err, 0) end
    end
    stub.PetHeaderUpdate = update
    function stub.PetHeaders()
        stub.secure = true
        stub.TEMPLATES.SecureGroupPetHeaderTemplate = function(h)
            h:Hide()
            h:SetScript("OnShow", update)
            h:SetScript("OnAttributeChanged", function(self, name)
                if name == "_ignore" or self:GetAttribute("_ignore") then return end
                if self:IsVisible() then update(self) end
            end)
            h:SetScript("OnEvent", function(self) if self:IsVisible() then update(self) end end)
            h:RegisterEvent("GROUP_ROSTER_UPDATE")
            h:RegisterEvent("UNIT_NAME_UPDATE")
            h:RegisterEvent("UNIT_PET")
        end
    end
end

stub.Reset()
return stub
