-- Daylight UI windows on a controller.
-- The game only gives the D-pad to windows it opened itself (ShowUIPanel), so
-- Daylight UI's windows have to announce themselves through
-- GamepadMode.FrameControlsManager's FrameShown / FrameHidden. Those are safe
-- for addons out of combat (the game wraps both); in combat they're refused
-- with "action blocked".
--   Pad.On()                 whether the game's controller UI is on
--   Pad.Follow(frame, close) keeps the game informed about frame; close is
--                            what B does. With frame.padSecond, opening next
--                            to another window leaves that one the focus
--                            (the bag)
--   Pad.Forget(frame)        removes a game window parked behind Daylight UI's from the
--                            game's list, so the D-pad never lands on it
--   Pad.Remember(frame)      puts it back on the list
--   Pad.Popup(frame, close)  a dropdown: takes the D-pad, then gives it back
--   Pad.Rescan(frame)        makes the game find a changed window's stops again
--   Pad.KeepOff(frame)       every frame while a parked game window is shown,
--                            since the game re-lists it on every page it opens
--   Pad.Settle(aim)          a list changed: the game finds its stops on the
--                            next frame, and the D-pad goes to aim (a button)
--                            or off a row that's gone
--   frame.padFirst()         the button the D-pad starts on, once per opening
--   entry.hold               { label, run(stop), when(stop) }: held for
--                            Pad.HOLD s instead of tapped (tap-or-hold)
--   frame.padTabs()          returns (list, at) for what LB / RB step through
--                            (default f.tabs); frame.padTabsLabel (text or a
--                            function) names them
--   frame.padScroll          the scroll frame the right stick scrolls (else the
--                            biggest one shown, see Pad.FindScroll; call
--                            Pad.Scrolls after a page change, Win.ShowPage)
--   stop.padStep(dir)        left / right change this stop's value once it's
--                            picked up (Pad.HoldSides, see W.PadRow);
--                            stop.padStepLabel names it
--
-- Combat hands the controller back. Every window the game knows about is
-- taken off its list right as the fight starts, the last moment it listens.
-- A window closed later couldn't be removed, and a listed window keeps the
-- game's input catcher blocking the D-pad and face buttons, abilities
-- included. Windows still open go back on the list when the fight ends. In
-- between they work with the mouse only, like windows opened in combat always
-- did.
--
-- The game's D-pad handling only has A and B. Every other button belongs to
-- the window, as on the game's own windows (merchant X buys a stack, mail X
-- opens all...). While one of Daylight UI's windows has focus (the game calls
-- FocusGamepad / UnfocusGamepad on it), LB / RB step through its tabs and
-- these are bound and listed in a small bar under it:
--   frame.padKeys            { { key = "X"|"Y"|"MENU_LEFT"|"MENU_RIGHT", label,
--                              run(stop), when(stop) }, ... }
--   frame.padSelect(stop)    what A says on this stop ("Buy", "Train"); nil = Select
--   entry.click              a game button's name; the key clicks it securely
--                            (the spellbook's micro button). Bound only while
--                            when() is true with no stop. Call
--                            Pad.Refresh(frame) after the window changes
--   entry.secure(stop)       returns a secure action's attributes ({ type =
--                            "spell", spell = id } or { type = "click",
--                            clickbutton = stop }); the key then clicks a secure
--                            button carrying them, with entry.button as the mouse
--                            button. For what addon code can't do itself: casting
--                            a spell, using a bag item. Rebound as the D-pad
--                            moves. The only kind of entry A can have
--   entry.after(stop)        a secure entry's follow-up, run right after its
--                            secure action (what the game's own click does next)
--   entry.key "B"            only as a follow entry: B does it instead of Back
--                            while it acts (a page's own way back)
--   frame.padHints()         a list of { keys, label } shown instead (the bind
--                            prompt, the chat's typing box: Pad.Take)
-- An entry whose when() returns false is hidden and does nothing. An entry
-- with a hold and no label of its own does nothing on a tap.
local ADDON_NAME, DUI = ...

local L = DUI.L
local Pad = {}
DUI.Pad = Pad

Pad.KEY_BUTTON = "DaylightUIPadKey" -- plus the key, e.g. DaylightUIPadKeyX
Pad.PREV_TAB = "DaylightUIPadPrevTab"
Pad.NEXT_TAB = "DaylightUIPadNextTab"

local told = setmetatable({}, { __mode = "k" }) -- frames the game knows are open
Pad.aimed = setmetatable({}, { __mode = "k" }) -- padFirst already ran for this opening
local followed = setmetatable({}, { __mode = "k" }) -- every frame the game is kept informed about
local manualFollow = setmetatable({}, { __mode = "k" }) -- HUD frames stay visible while not focused
local fight = false -- handed back, fight not over yet
-- Whether the unseen raid manager was on the game's list at the last Pad.HudChanged
-- (nil: not known, a fight started since).
local raidListed = false
local forgetting = setmetatable({}, { __mode = "k" }) -- parked game windows waiting for one of Daylight UI's to be listed

local function manager()
    if type(InputUtil) ~= "table" or type(InputUtil.IsGamepadUIEnabled) ~= "function" then return nil end
    if not InputUtil.IsGamepadUIEnabled() then return nil end
    return type(GamepadMode) == "table" and GamepadMode.FrameControlsManager or nil
end

function Pad.On() return manager() ~= nil end

-- Daylight UI's additions for the game's controller mode: on in every profile
-- while the game's controller mode is on, off the moment it's turned off.
function Pad.Features()
    return Pad.On()
end

-- The window's own buttons, LB, RB

local keys -- the frame Daylight UI's keys are bound on (created once, out of combat)

local function key(name, fallback)
    local k = _G[name]
    return type(k) == "string" and k or fallback
end

-- The game's key name for each of a window's buttons.
Pad.KEYS = {
    A = { "GAMEPAD_FACE_BOTTOM", "PAD1" },
    B = { "GAMEPAD_FACE_RIGHT", "PAD2" },
    X = { "GAMEPAD_FACE_LEFT", "PAD3" },
    Y = { "GAMEPAD_FACE_TOP", "PAD4" },
    MENU_LEFT = { "GAMEPAD_MENU_LEFT", "PADBACK" },
    MENU_RIGHT = { "GAMEPAD_MENU_RIGHT", "PADFORWARD" },
    -- D-pad left, only as a follow entry: a box inside a game window whose own
    -- footer takes the D-pad (the quest journal over the world map's log).
    LEFT = { "GAMEPAD_DPAD_LEFT", "PADDLEFT" },
}
local function keyOf(name) return key(Pad.KEYS[name][1], Pad.KEYS[name][2]) end
Pad.KeyOf = keyOf   -- "X" -> the game's key name for it ("PAD3")
Pad.GameKey = key   -- a game key global ("GAMEPAD_SHOULDER_LEFT"), else the fallback

-- The stop the D-pad is on: a button, or a frame that takes clicks (a gear slot).
local function stop()
    local nav = _G.SmartNavigation
    local b = type(nav) == "table" and nav.GetCurrentButton and nav:GetCurrentButton() or nil
    return type(b) == "table" and b or nil
end
Pad.Stop = stop

-- Makes a frame that only shows a tooltip a stop for the D-pad. The game's mark
-- only exists in its controller mode, so a frame made before that was turned on
-- is marked when it is.
local unmarked = setmetatable({}, { __mode = "k" })
function Pad.MakeStop(f)
    if type(SmartNavigation_MarkFrameFocusable) ~= "function" then
        unmarked[f] = true
        return
    end
    unmarked[f] = nil
    DUI.AfterCombat(function() SmartNavigation_MarkFrameFocusable(f) end, f)
end
DUI.On("PadChanged", function()
    for f in pairs(unmarked) do Pad.MakeStop(f) end
end)

-- Keeps an X the D-pad can stop on. The kit's X is skipped because B closes a
-- window, but one that deletes a list entry has no other button. Undone in any
-- mode, as the skip is: the controller can be turned on later.
function Pad.KeepStop(b)
    if type(SmartNavigation_ClearIgnoreStatus) ~= "function" then return end
    DUI.AfterCombat(function() SmartNavigation_ClearIgnoreStatus(b) end, b)
end

-- The visible tabs and which one is picked. frame.padTabs() can supply its
-- own (list, at): the options window's page tabs, else its pages.
local function tabsOf(f)
    if type(f.padTabs) == "function" then
        local list, at = f.padTabs()
        return type(list) == "table" and list or {}, at
    end
    local out, at = {}, nil
    if type(f.tabs) ~= "table" then return out end
    local current = f.tab or f.current
    for _, b in ipairs(f.tabs) do
        if b:IsShown() then
            out[#out + 1] = b
            if b.id == current then at = #out end
        end
    end
    return out, at
end

-- The tab LB (-1) or RB (1) goes to, or nil.
local function tabBeside(f, dir)
    local list, at = tabsOf(f)
    if #list < 2 then return nil end
    return list[((at or 1) - 1 + dir) % #list + 1]
end

function Pad.StepTab(dir)
    local f = Pad.focused or Pad.taken
    local b = f and tabBeside(f, dir)
    if b then b:Click() end
end

-- The focused window's entry for a key, if it can act on the stop right now.
-- What every Daylight UI window gets after its own entries: Y opens a list row's
-- right-click menu (More actions, as on the game's Communities window), and
-- the left menu button goes into the page's search box (the game's bags,
-- spellbook). entry.follow: bound only while it acts on the stop, again as
-- the D-pad moves, so a window without them leaves the keys to the game.
-- stop.padMore(stop) returns the menu's opener for a stop the kit doesn't know
-- (a raid tile), or nil when it has none right now.
local function moreOf(b)
    if type(b) ~= "table" then return nil end
    if type(b.padMore) == "function" then return b.padMore(b) end
    local spec = b.spec or b.lineSpec
    if type(spec) ~= "table" or spec.dim then return nil end
    if type(spec.onRightClick) == "function" then return spec.onRightClick end
    if type(spec.onMenu) == "function" then return spec.onMenu end   -- the finder's and Social's rows
    return nil
end

local function searchOf(f)
    local box = f and f.padSearch
    if type(box) == "table" and box:IsVisible() and (not box.IsEnabled or box:IsEnabled()) then return box end
    return nil
end

-- The footer's main button (Parts.Footer, the primary one), while it can be pressed.
local function mainOf(f)
    local foot = f and f.padFoot
    if type(foot) ~= "table" or not (foot.frame and foot.frame:IsVisible()) then return nil end
    for _, b in ipairs(foot.buttons or {}) do
        if b:IsShown() and type(b.spec) == "table" and b.spec.primary then
            if b.spec.off then return nil end
            return b
        end
    end
end

-- X presses the footer's main button, as the game's windows put their main
-- action on X; only on windows that don't bind X themselves.
Pad.FOOTER_KEY = { key = "X", follow = true,
    label = function() local b = mainOf(Pad.focused); return b and b.spec.text end,
    when = function() return mainOf(Pad.focused) ~= nil end,
    run = function() local b = mainOf(Pad.focused); if b then b:Click() end end }

Pad.DEFAULT_KEYS = {
    { key = "Y", follow = true, label = function() return CONTEXT_ACTION_LABEL_MORE_ACTIONS or L["More"] end,
      when = function(b) return moreOf(b) ~= nil end, run = function(b) local fn = moreOf(b); if fn then fn(b) end end },
    { key = "MENU_LEFT", follow = true, label = function() return SEARCH or L["Search"] end,
      when = function() return searchOf(Pad.focused) ~= nil end,
      run = function() local box = searchOf(Pad.focused); if box then box:SetFocus() end end },
}

-- A window's own entries, then the defaults (f.padNoDefaults leaves them out).
local function entriesOf(f)
    local own = type(f.padKeys) == "table" and f.padKeys or {}
    if f.padNoDefaults then return own end
    local out, ownX = {}, false
    for _, e in ipairs(own) do
        out[#out + 1] = e
        if e.key == "X" then ownX = true end
    end
    if not ownX then out[#out + 1] = Pad.FOOTER_KEY end
    for _, e in ipairs(Pad.DEFAULT_KEYS) do out[#out + 1] = e end
    return out
end
Pad.Entries = entriesOf

local function entryFor(f, name, at)
    if not f then return nil end
    for _, e in ipairs(entriesOf(f)) do
        if e.key == name and (not e.when or e.when(at)) then return e end
    end
end

-- An entry with hold = { label, run, when } runs normally on a tap and runs
-- hold.run when a key held Pad.HOLD s is let go, like the game's tap-or-hold
-- buttons (CreateTapOrHoldPromptedBinding, e.g. Create / Create all).
Pad.HOLD = 0.5
local holding

local pressed = {}
function Pad.Press(name, down)
    if down == false then
        -- A key up with no key down before it is a click from code, so treat it as a full press.
        if not pressed[name] then return Pad.Press(name, true) or Pad.Press(name, false) end
        pressed[name] = nil
        local h = holding
        holding = nil
        if not (h and h.name == name) then return end
        if not h.done then
            if h.e.run then h.e.run(h.at) end
        elseif not h.e.hold.when or h.e.hold.when(h.at) then
            h.e.hold.run(h.at)
        end
        return
    end
    pressed[name] = true
    local at = stop()
    local e = entryFor(Pad.focused or Pad.taken, name, at)
    if not e then return end
    if not e.hold then return e.run and e.run(at) end
    local h = { name = name, e = e, at = at }
    holding = h
    -- The timer only marks the hold. The hold itself runs on the key's release,
    -- because some of them (crafting all) are refused outside a real key press.
    C_Timer.After(Pad.HOLD, function()
        if holding == h then h.done = true end
    end)
end

local function buildKeys()
    if keys then return end
    keys = CreateFrame("Frame", nil, UIParent)
    for name, dir in pairs({ [Pad.PREV_TAB] = -1, [Pad.NEXT_TAB] = 1 }) do
        local b = CreateFrame("Button", name, UIParent)
        b:RegisterForClicks("AnyDown")
        b:SetScript("OnClick", function() Pad.StepTab(dir) end)
    end
    local twins = { "LB", "RB" }   -- for tabs only the game may open (frame.padTabCast)
    for name in pairs(Pad.KEYS) do
        twins[#twins + 1] = name
        local b = CreateFrame("Button", Pad.KEY_BUTTON .. name, UIParent)
        b:RegisterForClicks("AnyDown", "AnyUp")
        b:SetScript("OnClick", function(_, _, down) Pad.Press(name, down ~= false) end)
    end
    -- A secure twin per key: a binding's click is a hardware press, so the
    -- secure action it carries runs untainted.
    for _, name in ipairs(twins) do
        local s = CreateFrame("Button", Pad.SECURE_BUTTON .. name, UIParent, "SecureActionButtonTemplate")
        s:RegisterForClicks("AnyUp")
        s:SetAttribute("useOnKeyDown", false)
        s:HookScript("OnClick", function(self)
            local e, at = self.padEntry, self.padStop
            if e and e.once then Pad.Spent(self) end
            if e and e.after then DUI.SafeCall(e.after, at) end
            C_Timer.After(0, function() if Pad.focused then Pad.ShowHints(Pad.focused) end end)
        end)
    end
end

Pad.SECURE_BUTTON = "DaylightUIPadSecure" -- plus the key
-- Sets a key's secure twin to these attributes only, clearing the last ones.
-- The entry and stop are kept for entry.after.
local function arm(name, attrs, e, at)
    local s = _G[Pad.SECURE_BUTTON .. name]
    for k in pairs(s.padAttrs or {}) do s:SetAttribute(k, nil) end
    s.padAttrs, s.padEntry, s.padStop = attrs, e, at
    for k, v in pairs(attrs) do s:SetAttribute(k, v) end
end

-- D-pad left and right, taken while a stop that changes a value has focus (a
-- slider or dropdown row in the options), like the game's own Settings window
-- (Blizzard_SettingControls.lua). Holding repeats. The game's binding footer
-- isn't wrapped and writing to it taints, so this is Daylight UI's own override
-- binding, like X and Y.
Pad.SIDE_LEFT, Pad.SIDE_RIGHT, Pad.SIDE_DONE = "DaylightUIPadLeft", "DaylightUIPadRight", "DaylightUIPadDone"
Pad.REPEAT_WAIT, Pad.REPEAT_EVERY = 0.35, 0.07
local sides, sideFn, sideDone, held

local function letGo()
    DUI.StopRepeat(held)
    held = nil
end

local function press(dir)
    local fn = sideFn
    if not fn then return end
    held = DUI.Repeat(function() fn(dir) end, function() return sideFn == fn end,
        Pad.REPEAT_WAIT, Pad.REPEAT_EVERY)
end

-- fn(dir): -1 left, 1 right. done(): B, putting it down (else B is the
-- window's). Out of combat only (combat hands the controller back).
function Pad.HoldSides(fn, done)
    if not manager() or fight or InCombatLockdown() then return end
    letGo()
    sideFn, sideDone = fn, done
    if not sides then
        sides = CreateFrame("Frame", nil, UIParent)
        for name, dir in pairs({ [Pad.SIDE_LEFT] = -1, [Pad.SIDE_RIGHT] = 1 }) do
            local b = CreateFrame("Button", name, UIParent)
            b:RegisterForClicks("AnyDown", "AnyUp")
            b:SetScript("OnClick", function(_, _, down)
                if down then press(dir) else letGo() end
            end)
        end
        local b = CreateFrame("Button", Pad.SIDE_DONE, UIParent)
        b:RegisterForClicks("AnyDown")
        b:SetScript("OnClick", function() if sideDone then sideDone() end end)
    end
    ClearOverrideBindings(sides)
    SetOverrideBindingClick(sides, true, key("GAMEPAD_DPAD_LEFT", "PADDLEFT"), Pad.SIDE_LEFT)
    SetOverrideBindingClick(sides, true, key("GAMEPAD_DPAD_RIGHT", "PADDRIGHT"), Pad.SIDE_RIGHT)
    if done then SetOverrideBindingClick(sides, true, key("GAMEPAD_FACE_RIGHT", "PAD2"), Pad.SIDE_DONE) end
    if Pad.focused then Pad.ShowHints(Pad.focused) end
end

-- Gives left/right back to D-pad movement, but only if fn is still the holder.
function Pad.FreeSides(fn)
    if fn and sideFn ~= fn then return end
    letGo()
    sideFn, sideDone = nil, nil
    if sides and not InCombatLockdown() then ClearOverrideBindings(sides) end
    if Pad.focused and not InCombatLockdown() then Pad.ShowHints(Pad.focused) end
end

function Pad.HoldingSides() return sideFn ~= nil end

local function unbind()
    if keys then ClearOverrideBindings(keys) end
    Pad.FreeSides()
end

local boundAt -- the stop the secure entries were bound for
local boundSig -- which follow entries acted then, so a page change rebinds too

-- An entry with once = true acts one time, then rests until something it was
-- bound for changes, or this long: a profession's spell cast a second time
-- closes the window the first one opened.
Pad.ONCE = 0.5
function Pad.Spent(s)
    for k in pairs(s.padAttrs or {}) do s:SetAttribute(k, nil) end
    s.padAttrs = {}
    C_Timer.After(Pad.ONCE, function() boundSig = nil end)
end

-- The keys whose follow entries act on this stop now, as one string, and the
-- tabs when LB and RB carry a tab's own action.
local function followSig(f, at)
    local out, seen = {}, {}
    if f.padTabCast then
        local list, n = tabsOf(f)
        out[1] = tostring(n)
        for _, b in ipairs(list) do out[#out + 1] = tostring(b.id) end
    end
    for _, e in ipairs(entriesOf(f)) do
        if e.follow and not seen[e.key] and (not e.when or e.when(at)) then
            seen[e.key] = true
            out[#out + 1] = e.key
        end
    end
    return table.concat(out, ",")
end

-- LB or RB. frame.padTabCast(tab) gives a tab's secure action when a plain
-- click can't open it (a profession that only its spell opens), else nil.
local TAB_ENTRY = { once = true }
local function bindTab(f, name, k, plain, dir)
    local b = tabBeside(f, dir)
    if not b then return end
    local attrs = f.padTabCast and f.padTabCast(b)
    if attrs then arm(name, attrs, TAB_ENTRY, b) end
    SetOverrideBindingClick(keys, true, k, attrs and Pad.SECURE_BUTTON .. name or plain)
end

local function bind(f)
    buildKeys()
    ClearOverrideBindings(keys)
    bindTab(f, "LB", key("GAMEPAD_SHOULDER_LEFT", "PADLSHOULDER"), Pad.PREV_TAB, -1)
    bindTab(f, "RB", key("GAMEPAD_SHOULDER_RIGHT", "PADRSHOULDER"), Pad.NEXT_TAB, 1)
    local done = {}
    local at = stop()
    boundAt, boundSig = at, followSig(f, at)
    for _, e in ipairs(entriesOf(f)) do
        if not done[e.key] then
            if e.follow then
                if not e.when or e.when(at) then
                    done[e.key] = true
                    SetOverrideBindingClick(keys, true, keyOf(e.key), Pad.KEY_BUTTON .. e.key)
                end
            elseif e.secure then
                local attrs = (not e.when or e.when(at)) and e.secure(at) or nil
                if attrs then
                    done[e.key] = true
                    arm(e.key, attrs, e, at)
                    SetOverrideBindingClick(keys, true, keyOf(e.key), Pad.SECURE_BUTTON .. e.key, e.button or "LeftButton")
                end
            elseif e.key == "A" or e.key == "B" then
                -- A and B stay the game's unless an entry takes them for this stop.
            elseif not e.click then
                done[e.key] = true
                SetOverrideBindingClick(keys, true, keyOf(e.key), Pad.KEY_BUTTON .. e.key)
            elseif (not e.when or e.when(nil)) and _G[e.click] then
                done[e.key] = true
                SetOverrideBindingClick(keys, true, keyOf(e.key), e.click)
            end
        end
    end
end

-- A window changed what it shows (the NPC window going from a quest to a
-- trainer), so rebind and relabel its buttons.
function Pad.Refresh(f)
    if (Pad.focused or Pad.taken) ~= f or Pad.prompt or InCombatLockdown() then return end
    bind(f)
    Pad.ShowHints(f)
end

-- Button hints under the window

-- The game's own glyphs (they match the controller: Xbox, PlayStation...)
-- in Daylight UI's shell. The game's footer can't be used: it isn't wrapped,
-- so writing to it taints the controller code.
Pad.HINT_GAP, Pad.HINT_ICON, Pad.HINT_PAD = 6, 18, 12

local hints

local function hintPiece(i)
    local p = hints.pieces[i]
    if p then return p end
    p = CreateFrame("Frame", nil, hints)
    p:SetHeight(Pad.HINT_ICON)
    p.icons = {}
    p.text = DUI.Style.Text(p, DUI.Style.SIZE.small, "LEFT")
    hints.pieces[i] = p
    return p
end

local function hintIcon(p, n)
    local ic = p.icons[n]
    if ic then return ic end
    ic = CreateFrame("Frame", nil, p, "InputIconTextureFrameTemplate")
    ic:SetSize(Pad.HINT_ICON, Pad.HINT_ICON)
    ic:SetPoint("LEFT", p, "LEFT", (n - 1) * (Pad.HINT_ICON + 2), 0)
    p.icons[n] = ic
    return ic
end

-- What the buttons do in this window, in the game's order: A, the window's
-- own buttons, tabs, windows, B.
local function labelOf(e, at)
    if type(e.label) == "function" then return e.label(at) end
    return e.label
end

-- Whether an entry acts on this stop: its when(), and for a secure one an action.
local function acts(e, at)
    if e.when and not e.when(e.click and nil or at) then return false end
    return not e.secure or e.secure(at) ~= nil
end

function Pad.HintList(f)
    if type(f.padHints) == "function" then return f.padHints() end
    local m = manager()
    local at = stop()
    local out = {}
    local list = entriesOf(f)
    local a
    for _, e in ipairs(list) do
        if e.key == "A" and e.secure and acts(e, at) then a = labelOf(e, at); break end
    end
    -- padSelect may return false, meaning A does nothing on this stop (a slider row).
    if a == nil then a = f.padSelect and f.padSelect(at) end
    if a ~= false then out[1] = { { key("GAMEPAD_FACE_BOTTOM", "PAD1") }, a or ACTION_LABEL_SELECT or L["Select"] } end
    if sideFn then
        out[#out + 1] = { { key("GAMEPAD_DPAD_LEFT", "PADDLEFT"), key("GAMEPAD_DPAD_RIGHT", "PADDRIGHT") },
                          at and at.padStepLabel or L["Change"] }
    end
    local done = { A = true, B = true }
    for _, e in ipairs(list) do
        if not done[e.key] and acts(e, at) then
            done[e.key] = true
            local label = labelOf(e, at)
            if label then out[#out + 1] = { { keyOf(e.key) }, label } end
            local h = e.hold
            if h and (not h.when or h.when(at)) then
                out[#out + 1] = { { keyOf(e.key) }, string.format(L["Hold: %s"],
                    type(h.label) == "function" and h.label(at) or h.label) }
            end
        end
    end
    if #tabsOf(f) > 1 then
        out[#out + 1] = { { key("GAMEPAD_SHOULDER_LEFT", "PADLSHOULDER"),
                            key("GAMEPAD_SHOULDER_RIGHT", "PADRSHOULDER") },
                          (type(f.padTabsLabel) == "function" and f.padTabsLabel() or f.padTabsLabel) or L["Tabs"] }
    end
    if m and type(m.shownFrames) == "table" and #m.shownFrames > 1 then
        out[#out + 1] = { { key("GAMEPAD_TRIGGER_LEFT", "PADLTRIGGER"),
                            key("GAMEPAD_TRIGGER_RIGHT", "PADRTRIGGER") }, L["Windows"] }
    end
    local back = sideDone and (DONE or L["Done"]) or nil
    for _, e in ipairs(list) do
        if not back and e.key == "B" and acts(e, at) then back = labelOf(e, at) end
    end
    -- padGameBack: a box sitting in a game window whose own footer already says Back.
    if back or not f.padGameBack then
        out[#out + 1] = { { key("GAMEPAD_FACE_RIGHT", "PAD2") }, back or FRAME_ACTION_BACK or L["Back"] }
    end
    return out
end

-- A list's labels, used to tell when the bar needs a new layout.
local function said(list)
    local out = {}
    for _, row in ipairs(list) do out[#out + 1] = table.concat(row[1], "+") .. "=" .. tostring(row[2]) end
    return table.concat(out, ";")
end

function Pad.ShowHints(f)
    local Style = DUI.Style
    if not hints then
        hints = CreateFrame("Frame", nil, UIParent)
        hints.pieces = {}
        hints:SetFrameStrata("DIALOG")
        hints:SetHeight(Pad.HINT_ICON + 2 * Pad.HINT_GAP)
        hints:SetClampedToScreen(true)
        Style.Shell(hints, { window = true })
        Pad.hints = hints
    end
    local list = Pad.HintList(f)
    local words = said(list)
    if hints.words == words and hints.owner == f and hints:IsShown() and not hints.gone then return end
    hints.words, hints.owner = words, f
    local x = Pad.HINT_PAD
    for i, row in ipairs(list) do
        local p = hintPiece(i)
        for n, k in ipairs(row[1]) do
            local ic = hintIcon(p, n)
            if ic.SetInputKey then ic:SetInputKey(k) end
            ic:Show()
        end
        for n = #row[1] + 1, #p.icons do p.icons[n]:Hide() end
        local iconW = #row[1] * (Pad.HINT_ICON + 2)
        p.text:ClearAllPoints()
        p.text:SetPoint("LEFT", p, "LEFT", iconW + 2, 0)
        p.text:SetText(row[2])
        Style.InkText(p.text, "LABEL")
        local w = iconW + 2 + p.text:GetStringWidth()
        p:SetWidth(w)
        p:ClearAllPoints()
        p:SetPoint("LEFT", hints, "LEFT", x, 0)
        p:Show()
        x = x + w + Pad.HINT_PAD
    end
    for i = #list + 1, #hints.pieces do hints.pieces[i]:Hide() end
    hints:SetWidth(x)
    hints:ClearAllPoints()
    if type(f.padHintsPlace) == "function" then
        f.padHintsPlace(hints)
    else
        hints:SetPoint("TOP", f, "BOTTOM", 0, -Pad.HINT_GAP)
    end
    if not hints:IsShown() or hints.gone then
        hints.gone = nil
        hints:Show()
        DUI.Motion.Fade(hints, 0, 1, DUI.Motion.FAST)
    end
end

function Pad.HideHints()
    if not hints or not hints:IsShown() then return end
    hints.gone = true
    DUI.Motion.Fade(hints, 1, 0, DUI.Motion.FAST)
    C_Timer.After(DUI.Motion.FAST, function()
        if hints.gone then
            hints.gone = nil
            hints:Hide()
        end
    end)
end

-- What A, X and Y say depends on the stop, so it's rechecked every
-- Pad.HINT_EVERY s while a window with its own labels has focus. There's no
-- way to know when the D-pad moves short of hooking the game.
Pad.HINT_EVERY = 0.15
local watching
local takenScroll -- below
local function watchHints()
    local f = Pad.focused or Pad.taken
    if not f then watching = nil; return end
    -- A secure entry carries the stop's own action (this spell, this item), so
    -- it's armed again once the D-pad moves.
    if Pad.prompt then C_Timer.After(Pad.HINT_EVERY, watchHints); return end   -- the bind prompt has the bar
    -- In a fight the buttons are the action bars', so there's no bar to show.
    if fight or InCombatLockdown() then C_Timer.After(Pad.HINT_EVERY, watchHints); return end
    do
        local at = stop()
        if at ~= boundAt then
            for _, e in ipairs(entriesOf(f)) do
                if e.secure or e.follow then bind(f); break end
            end
        elseif followSig(f, at) ~= boundSig then
            bind(f)
        end
    end
    Pad.ShowHints(f)
    takenScroll()
    Pad.TakenStop()
    C_Timer.After(Pad.HINT_EVERY, watchHints)
end

-- Putting a spell or item on the game's controller bars

-- The game's own bind screen (GamepadActionBarEditFrame:BindSpell and the
-- rest) isn't wrapped: started from addon code it suspends the window and
-- writes the game's binding stack, which taints the controller for the rest
-- of the session. All it ends in is a pickup and PlaceAction on the slot that
-- was pressed, so this does just that: a small prompt waits for a press on
-- the bars and puts the action there.
--   Pad.BindAction({ icon, name, pickup = fn })   out of combat; true if shown
--   Pad.EndBind()                                  cancels it

-- The controller bars: 3 pages of 4 bars of 8 buttons; the triggers held pick
-- the bar (none, LT, RT, both), buttons in Bindings.xml order (D-pad left, up,
-- right, down, then face left, up, right, down). The top bar's 4 face buttons
-- (jump, interact...) hold no action and take no storage, so storage runs 28
-- slots a page, bar by bar: seen in game (/dui padbars), where the game's own
-- buttons read top 181-184, LT 185-192, RT 193-200, both 201-208. Its helper
-- GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID (32 a page) doesn't match.
Pad.BAR_PAGES, Pad.BAR_PAGE_SLOTS, Pad.BAR_SIZE, Pad.BAR_RESERVED = 3, 28, 8, 4
Pad.BAR_BUTTONS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
Pad.BAR_NAMES = { [0] = "topBar", "leftBar", "rightBar", "bottomBar" }   -- the game's PageUnit.actionBars
Pad.BIND_BUTTON = "DaylightUIPadBind" -- plus 1-8, LT, RT, PREV, NEXT
Pad.PROMPT_W, Pad.PROMPT_ICON = 420, 40

-- The bar the game shows for this trigger state: its own pick (PageUnit's
-- ActionBarModKeyDownStateCheck) takes an override bar that's active over it,
-- such as the stance bar the game lays over the RT bar (seen in game). Its
-- check only reads. A pet's possess bar holds pet actions, never a spell: false.
local function shownBar(unit, bar)
    for _, over in ipairs(type(unit.overrideBars) == "table" and unit.overrideBars or {}) do
        if type(over) == "table" and type(over.IsBarActivelyOverridingActionBar) == "function" then
            local ok, on = pcall(over.IsBarActivelyOverridingActionBar, over, bar)
            if ok and on then
                if over == unit.actionBars.possessBar then return false end
                return over
            end
        end
    end
    return bar
end

-- The game's own button for this bar and index on this page, with the page
-- it shows now. An override bar counts only on the page shown.
local function gameButton(page, bar, index)
    local main = _G.GamepadMainActionBarFrame
    local unit = type(main) == "table" and main.PageUnit
    local bars = type(unit) == "table" and unit.actionBars
    local b = type(bars) == "table" and bars[Pad.BAR_NAMES[bar]]
    if type(b) ~= "table" then return nil end
    local shown = type(unit.PageTracker) == "table" and unit.PageTracker.currentPage
    if type(shown) ~= "number" or shown < 1 or shown > Pad.BAR_PAGES then return nil end
    if page == shown then
        b = shownBar(unit, b)
        if b == false then return false end
    end
    local button = b.GetActionButtonByIndex and b:GetActionButtonByIndex(index)
    if type(button) ~= "table" then return nil end
    return button, shown
end

-- The storage slot a press lands on, or nil for a button that holds none.
-- Read off the game's own button (its ID is the slot on the page it shows), so
-- it's the slot the bar really uses; other pages are a page's slots away.
function Pad.SlotOf(page, bar, index)
    local button, shown = gameButton(page, bar, index)
    if button == false then return nil end
    if button then
        local id = button:GetID()
        if type(id) ~= "number" or id <= 0 then return nil end
        if page == shown then return id end
        return id + (page - shown) * Pad.BAR_PAGE_SLOTS
    end
    local U = C_GamepadUI
    local first = type(U) == "table" and U.GetFirstGamepadActionStorageSlotIndex and U.GetFirstGamepadActionStorageSlotIndex()
    if type(first) ~= "number" then return nil end
    local at = bar * Pad.BAR_SIZE + index - 1
    if at >= Pad.BAR_SIZE then
        at = at - Pad.BAR_RESERVED
    elseif at >= Pad.BAR_RESERVED then
        return nil
    end
    return first + (page - 1) * Pad.BAR_PAGE_SLOTS + at
end

local function barKey(i) return GetBindingKey("GAMEPADACTIONBUTTON" .. i) or Pad.BAR_BUTTONS[i] end

-- The page the game's bars show now (its special page counts as the first).
local function barPage()
    local bars = _G.GamepadMainActionBarFrame
    local unit = type(bars) == "table" and bars.PageUnit
    local page = type(unit) == "table" and type(unit.PageTracker) == "table" and unit.PageTracker.currentPage
    if type(page) ~= "number" or page < 1 or page > Pad.BAR_PAGES then return 1 end
    return page
end
Pad.BarPage = barPage

local lost, lostAt -- the last Daylight UI window to lose the focus, and when
local lostWindow -- the last one that isn't a menu (Pad.Popup): the window a menu was opened over
local bindOwner, wanted
-- The window a prompt was asked from. A pick in a dropdown (a bag item's Y
-- menu) starts the prompt while the menu has the D-pad; the menu then closes
-- and the game hands the D-pad back to that window, which mustn't end it.
local promptOwner
local page = 1
-- Select switches the prompt between putting the action on and emptying the
-- button pressed (the face buttons and the D-pad all stand for buttons there).
local clearing = false
function Pad.Clearing() return clearing end
-- An extra button holding one of the player's wheels is held: the wheel is up
-- over it, the right stick points at a place, and letting go of the button puts
-- the action there (or, clearing, empties it), as using the wheel does.
local wheelFill, wheelKey
local putWheel   -- below
function Pad.WheelFill() return wheelFill end

-- The trigger keys the game reads as its bar modifiers (GamepadMode.IsLeftModifierDown).
local function modKey(side)
    if side == "LT" then return GetBindingKey("GAMEPADLEFTMOD", 1) or key("GAMEPAD_TRIGGER_LEFT", "PADLTRIGGER") end
    return GetBindingKey("GAMEPADRIGHTMOD", 1) or key("GAMEPAD_TRIGGER_RIGHT", "PADRTRIGGER")
end

-- Held right now, read from the key as the game does, so a missed release
-- can't leave a trigger counted as held.
local function held(side) return IsKeyDown(modKey(side)) == true end
-- Whether a controller button is down, read off the controller's own state as
-- of the last Pad.ReadState (one read serves every button asked about), or off
-- the key where the client has no such state.
local padIndex, padState = {}, nil
function Pad.ReadState()
    local G = C_GamePad
    padState = type(G) == "table" and G.GetDeviceMappedState and G.GetDeviceMappedState() or nil
end
function Pad.Down(name)
    local G = C_GamePad
    if type(name) ~= "string" then return false end
    if type(G) ~= "table" or not (G.GetDeviceMappedState and G.ButtonBindingToIndex) then return IsKeyDown(name) == true end
    local buttons = type(padState) == "table" and padState.buttons
    if type(buttons) ~= "table" then return IsKeyDown(name) == true end
    local i = padIndex[name]
    if not i then
        i = G.ButtonBindingToIndex(name)
        if type(i) ~= "number" or i < 0 then return IsKeyDown(name) == true end
        i = i + 1
        padIndex[name] = i
    end
    return buttons[i] == true
end
Pad.TriggerKey = modKey     -- "LT" or "RT" -> the key bound as that bar modifier
-- side: "LT" or "RT".
function Pad.TriggerHeld(side)
    Pad.ReadState()
    return Pad.Down(modKey(side))
end

-- With Daylight UI's extra buttons on (ActionBars' PadExtra.lua sets Pad.Extra),
-- the prompt also offers L3 and R3.
local function extraOn() return type(Pad.Extra) == "table" and Pad.Extra.On() == true end

local function bindHints()
    local out = {
        { { key("GAMEPAD_TRIGGER_LEFT", "PADLTRIGGER"), key("GAMEPAD_TRIGGER_RIGHT", "PADRTRIGGER") }, L["Other bars"] },
    }
    if extraOn() then
        -- LB and RB are extra buttons too (with a trigger): the page stays the one up.
        out[#out + 1] = { { "PADLSTICK", "PADRSTICK" }, L["Extra buttons"] }
    else
        out[#out + 1] = { { key("GAMEPAD_SHOULDER_LEFT", "PADLSHOULDER"), key("GAMEPAD_SHOULDER_RIGHT", "PADRSHOULDER") },
                          string.format(L["Page %d"], page) }
    end
    out[#out + 1] = { { keyOf("MENU_LEFT") }, clearing and L["Put on"] or L["Clear a button"] }
    out[#out + 1] = { { key("GAMEPAD_FACE_RIGHT", "PAD2") }, CANCEL or L["Cancel"] }
    return out
end

-- Where each button sits on its cross, in cells from the cross's middle:
-- the D-pad's four on the left cross, the face buttons on the right.
Pad.CROSS = { { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } }
-- With Daylight UI's extra buttons on, as on the bars: LB left of the D-pad's up
-- and RB right of the face buttons' up (with a trigger held), L3 left of the
-- D-pad's down and R3 right of the face buttons' down: { cross (1 left, 2
-- right), cell, key }.
Pad.EXTRA_CELLS = { LB = { 1, { -1, 1 }, "PADLSHOULDER" }, RB = { 2, { 1, 1 }, "PADRSHOULDER" },
                    L3 = { 1, { -1, -1 }, "PADLSTICK" }, R3 = { 2, { 1, -1 }, "PADRSTICK" } }
Pad.CELL, Pad.CELL_GAP, Pad.CROSS_GAP = 30, 4, 48
Pad.PROMPT_HOLD = 0.6 -- s the placed spell stays in view before the prompt goes

local function makeCell(parent)
    local Style = DUI.Style
    local c = CreateFrame("Frame", nil, parent)
    c:SetSize(Pad.CELL, Pad.CELL)
    Style.Shell(c, { borderPx = 1, noBevel = true })
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", c, "TOPLEFT", 1, -1)
    c.icon:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -1, 1)
    Style.CropIcon(c.icon)
    c.glyph = CreateFrame("Frame", nil, c, "InputIconTextureFrameTemplate")
    c.glyph:SetSize(Pad.HINT_ICON - 2, Pad.HINT_ICON - 2)
    c.glyph:SetPoint("CENTER", c, "BOTTOMRIGHT", -3, 3)
    return c
end

local function makeGlyph(parent)
    local g = CreateFrame("Frame", nil, parent, "InputIconTextureFrameTemplate")
    g:SetSize(Pad.HINT_ICON, Pad.HINT_ICON)
    return g
end

local function prompt()
    if Pad.promptFrame then return Pad.promptFrame end
    local Style = DUI.Style
    local pad, step = Pad.HINT_PAD, Pad.CELL + Pad.CELL_GAP
    local cross = 3 * Pad.CELL + 2 * Pad.CELL_GAP
    local barW, barH = 2 * cross + Pad.CROSS_GAP, Pad.HINT_ICON + 4 + cross
    local p = CreateFrame("Frame", nil, UIParent)
    -- Above the window it came from, the options window too (DIALOG, raised).
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetSize(Pad.PROMPT_W, pad + Pad.PROMPT_ICON + pad + barH + pad)
    p:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    Style.Shell(p, { bgAlpha = 1 })   -- solid: it sits over the window it came from
    p.well = CreateFrame("Frame", nil, p)
    p.well:SetSize(Pad.PROMPT_ICON, Pad.PROMPT_ICON)
    p.well:SetPoint("TOPLEFT", p, "TOPLEFT", pad, -pad)
    Style.Shell(p.well, { borderPx = 1, noBevel = true })
    p.icon = p.well:CreateTexture(nil, "ARTWORK")
    p.icon:SetAllPoints(p.well)
    Style.CropIcon(p.icon)
    p.name = Style.Text(p, Style.SIZE.head, "LEFT")
    p.name:SetPoint("TOPLEFT", p.well, "TOPRIGHT", 10, -1)
    p.name:SetPoint("RIGHT", p, "RIGHT", -pad, 0)
    p.name:SetWordWrap(false)
    p.text = Style.Text(p, Style.SIZE.small, "LEFT")
    p.text:SetPoint("BOTTOMLEFT", p.well, "BOTTOMRIGHT", 10, 1)
    p.text:SetPoint("RIGHT", p, "RIGHT", -pad, 0)
    -- The bar the next press lands on, as two crosses, with the triggers held lit.
    p.bar = CreateFrame("Frame", nil, p)
    p.bar:SetSize(barW, barH)
    p.bar:SetPoint("TOP", p, "TOP", 0, -(pad + Pad.PROMPT_ICON + pad))
    p.cells = {}
    for i = 1, Pad.BAR_SIZE do
        local c = makeCell(p.bar)
        local spot = Pad.CROSS[i]
        local mid = (i <= 4) and (cross / 2) or (cross + Pad.CROSS_GAP + cross / 2)
        c:SetPoint("CENTER", p.bar, "TOPLEFT", mid + spot[1] * step, -(Pad.HINT_ICON + 4 + cross / 2) + spot[2] * step)
        p.cells[i] = c
    end
    p.extras = {}
    for which, spot in pairs(Pad.EXTRA_CELLS) do
        local c = makeCell(p.bar)
        local mid = spot[1] == 1 and (cross / 2) or (cross + Pad.CROSS_GAP + cross / 2)
        c:SetPoint("CENTER", p.bar, "TOPLEFT", mid + spot[2][1] * step, -(Pad.HINT_ICON + 4 + cross / 2) + spot[2][2] * step)
        c:Hide()
        p.extras[which] = c
    end
    p.lt, p.rt = makeGlyph(p.bar), makeGlyph(p.bar)
    p.lt:SetPoint("TOPLEFT", p.bar, "TOPLEFT", 0, 0)
    p.rt:SetPoint("TOPRIGHT", p.bar, "TOPRIGHT", 0, 0)
    p.page = Style.Text(p.bar, Style.SIZE.small, "CENTER")
    p.page:SetPoint("TOP", p.bar, "TOP", 0, -2)
    p.padHints = bindHints
    p:Hide()
    Pad.promptFrame = p
    return p
end

-- The set of Daylight UI's extra buttons for each bar (barOf).
Pad.EXTRA_SETS = { [0] = "top", "left", "right", "bottom" }

local function barOf() return (held("LT") and 1 or 0) + (held("RT") and 2 or 0) end

-- Paints the preview: what's on each button of the bar the triggers pick.
-- moved fades the crosses in, as the bar changes under them.
local function paintBar(moved)
    local p = Pad.prompt
    if not p then return end
    local bar = barOf()
    for i, c in ipairs(p.cells) do
        local slot = Pad.SlotOf(page, bar, i)
        local tex = slot and GetActionTexture(slot) or nil
        c.icon:SetTexture(tex)
        c.icon:SetShown(tex ~= nil)
        -- The top bar's face buttons hold nothing; a game command (Autorun,
        -- Ping) goes on an extra button only.
        c:SetAlpha(slot and not (wanted and wanted.action) and 1 or 0.3)
        if c.glyph.SetInputKey then c.glyph:SetInputKey(barKey(i)) end
    end
    -- The extra buttons of the set the triggers pick.
    local extra = extraOn()
    for which, c in pairs(p.extras) do
        local has = extra and Pad.Extra.Has(Pad.EXTRA_SETS[bar], which)
        c:SetShown(has == true)
        if has then
            local tex = Pad.Extra.Look(Pad.EXTRA_SETS[bar], which, page)
            c.icon:SetTexture(tex)
            c.icon:SetShown(tex ~= nil)
            if c.glyph.SetInputKey then c.glyph:SetInputKey(Pad.EXTRA_CELLS[which][3]) end
        end
    end
    if p.lt.SetInputKey then p.lt:SetInputKey(modKey("LT")) end
    if p.rt.SetInputKey then p.rt:SetInputKey(modKey("RT")) end
    local M = DUI.Motion
    M.Fade(p.lt, p.lt:GetAlpha(), held("LT") and 1 or 0.3, M.FAST)
    M.Fade(p.rt, p.rt:GetAlpha(), held("RT") and 1 or 0.3, M.FAST)
    p.page:SetText(string.format(L["Page %d"], page))
    DUI.Style.InkText(p.page, "LABEL")
    if moved then M.Fade(p.bar, 0.4, 1, M.FAST) end
end

-- What the prompt says and shows for putting on or emptying.
local function paintMode()
    local p = Pad.prompt
    if not p then return end
    if clearing then
        p.text:SetText(L["Press the button to empty it. Hold a trigger for its bar."])
        DUI.Style.InkText(p.text, "WARN")
    elseif wheelFill then
        p.text:SetText(L["Point the right stick at a place on the wheel and let it go back, or let go of the button."])
        DUI.Style.InkText(p.text, "VALUE")
    elseif wanted and wanted.action then
        p.text:SetText(L["Now press an extra button: L3, R3, or LB or RB with a trigger."])
        DUI.Style.InkText(p.text, "VALUE")
    else
        p.text:SetText(L["Press the button to put it on. Hold a trigger for its bar."])
        DUI.Style.InkText(p.text, "TEXT")
    end
    p.icon:SetDesaturated(clearing)
    p.icon:SetAlpha(clearing and 0.4 or 1)
end

-- Empties a bar button: its action picked up and dropped, as when dragged off.
local function clearSlot(slot)
    if InCombatLockdown() then return false end
    if not HasAction(slot) then return true end
    ClearCursor()
    PickupAction(slot)
    ClearCursor()
    return not HasAction(slot)
end

local function placeOn(slot)
    if InCombatLockdown() or not wanted.pickup then return false end   -- a game command: extras only
    ClearCursor()
    wanted.pickup()
    if not GetCursorInfo() then return false end
    PlaceAction(slot)
    ClearCursor()   -- what was in the slot comes onto the cursor; it's dropped, as on the game's bind
    return true
end

local function pressBar(i)
    local p = Pad.prompt
    if not p then return end
    if wheelFill then return end   -- the wheel is up: the stick picks
    local slot = Pad.SlotOf(page, barOf(), i)
    if not slot then
        if barKey(i) == key("GAMEPAD_FACE_RIGHT", "PAD2") then Pad.EndBind() end   -- B on the top bar holds nothing: cancel
        return
    end
    local placed
    if clearing then placed = clearSlot(slot) else placed = placeOn(slot) end
    if placed then
        -- Show it land: the new icon pops into the pressed button before the prompt goes.
        paintBar()
        DUI.Motion.Pop(p.cells[i].icon, 0.5)
    end
    Pad.EndBind(placed)
end

-- An extra button (L3 or R3) on the set the triggers pick.
local function pressExtra(which)
    if not (Pad.prompt and wanted and extraOn()) or InCombatLockdown() then return false end
    local set = Pad.EXTRA_SETS[barOf()]
    if not Pad.Extra.Has(set, which) then return false end
    if wheelFill then return true end
    -- One of the player's wheels there: up over it, a place picked with the
    -- right stick while the button is held (pressExtraUp puts it on).
    local wheel = not wanted.action and Pad.Extra.WheelOn and Pad.Extra.WheelOn(set, which, page)
    if wheel then
        if not Pad.Extra.WheelOpen(wheel, set, which, function(place)
            if wheelFill == wheel then
                Pad.Extra.WheelClose()
                putWheel(place)
            end
        end) then return true end
        wheelFill, wheelKey = wheel, which
        paintMode()
        return true
    end
    local placed
    if clearing then
        placed = Pad.Extra.Clear(set, which, page) == true
    elseif wanted.action then
        placed = Pad.Extra.PutAction(set, which, wanted.action, page) == true
    else
        ClearCursor()
        wanted.pickup()
        placed = GetCursorInfo() ~= nil and Pad.Extra.Put(set, which, page) == true
        ClearCursor()
    end
    if placed then
        paintBar()
        DUI.Motion.Pop(Pad.prompt.extras[which].icon, 0.5)
    end
    Pad.EndBind(placed)
    return true
end

-- An extra button let go: a wheel up from it puts the action on the place the
-- right stick points at; with the stick in the middle the prompt waits again.
putWheel = function(place)
    local id = wheelFill
    wheelFill, wheelKey = nil, nil
    local placed = false
    if place and clearing then
        placed = Pad.Extra.ClearWheel(id, place) == true
    elseif place and wanted.pickup then
        ClearCursor()
        wanted.pickup()
        placed = GetCursorInfo() ~= nil and Pad.Extra.PutWheel(id, place) == true
        ClearCursor()
    end
    Pad.EndBind(placed)
end
local function pressExtraUp(which)
    if not (Pad.prompt and wheelFill and which == wheelKey) then return end
    -- Nothing pointed at: the wheel stays up (a tilt let go picks).
    local place = Pad.Extra.WheelClose(true)
    if place then putWheel(place) end
end

local function buildBind()
    if bindOwner then return end
    bindOwner = CreateFrame("Frame", nil, UIParent)
    for i = 1, Pad.BAR_SIZE do
        local b = CreateFrame("Button", Pad.BIND_BUTTON .. i, UIParent)
        b:RegisterForClicks("AnyDown")
        b:SetScript("OnClick", function() pressBar(i) end)
    end
    for _, side in ipairs({ "LT", "RT" }) do
        local b = CreateFrame("Button", Pad.BIND_BUTTON .. side, UIParent)
        b:RegisterForClicks("AnyDown", "AnyUp")
        b:SetScript("OnClick", function() paintBar(true) end)
    end
    -- When a window gets the D-pad, the game sets its own keys for it (LT and RT
    -- step between windows) and then fires this refresh: the prompt's keys go
    -- back on top, since the keys set last win.
    if EventRegistry and EventRegistry.RegisterCallback then
        DUI.SafeCall(EventRegistry.RegisterCallback, EventRegistry, "Gamepad.RefreshFrameFocus", function()
            if Pad.prompt then Pad.PromptKeys() end
        end, bindOwner)
    end
    local mode = CreateFrame("Button", Pad.BIND_BUTTON .. "CLEAR", UIParent)
    mode:RegisterForClicks("AnyDown")
    mode:SetScript("OnClick", function()
        if not Pad.prompt then return end
        clearing = not clearing
        paintMode()
        paintBar(true)
        Pad.ShowHints(Pad.prompt)
    end)
    for _, which in ipairs({ "L3", "R3" }) do
        local b = CreateFrame("Button", Pad.BIND_BUTTON .. which, UIParent)
        b:RegisterForClicks("AnyDown", "AnyUp")
        b:SetScript("OnClick", function(_, _, down)
            if down then pressExtra(which) else pressExtraUp(which) end
        end)
    end
    for name, dir in pairs({ PREV = -1, NEXT = 1 }) do
        local b = CreateFrame("Button", Pad.BIND_BUTTON .. name, UIParent)
        b:RegisterForClicks("AnyDown", "AnyUp")
        b:SetScript("OnClick", function(_, _, down)
            local which = dir < 0 and "LB" or "RB"
            if not down then return pressExtraUp(which) end
            -- With the extra buttons on LB and RB are extras (with a trigger held)
            -- and never turn the page.
            if extraOn() then
                if barOf() ~= 0 then pressExtra(dir < 0 and "LB" or "RB") end
                return
            end
            page = (page - 1 + dir) % Pad.BAR_PAGES + 1
            paintBar(true)
            if Pad.prompt then Pad.ShowHints(Pad.prompt) end
        end)
    end
end

-- The prompt's keys: the bar buttons, the triggers and the shoulders. Set
-- again on each Gamepad.RefreshFrameFocus (see buildBind).
function Pad.PromptKeys()
    if not (Pad.prompt or wanted) or not bindOwner or InCombatLockdown() then return end
    ClearOverrideBindings(bindOwner)
    for i = 1, Pad.BAR_SIZE do SetOverrideBindingClick(bindOwner, true, barKey(i), Pad.BIND_BUTTON .. i) end
    SetOverrideBindingClick(bindOwner, true, modKey("LT"), Pad.BIND_BUTTON .. "LT")
    SetOverrideBindingClick(bindOwner, true, modKey("RT"), Pad.BIND_BUTTON .. "RT")
    SetOverrideBindingClick(bindOwner, true, key("GAMEPAD_SHOULDER_LEFT", "PADLSHOULDER"), Pad.BIND_BUTTON .. "PREV")
    SetOverrideBindingClick(bindOwner, true, key("GAMEPAD_SHOULDER_RIGHT", "PADRSHOULDER"), Pad.BIND_BUTTON .. "NEXT")
    SetOverrideBindingClick(bindOwner, true, keyOf("MENU_LEFT"), Pad.BIND_BUTTON .. "CLEAR")
    if extraOn() then
        SetOverrideBindingClick(bindOwner, true, "PADLSTICK", Pad.BIND_BUTTON .. "L3")
        SetOverrideBindingClick(bindOwner, true, "PADRSTICK", Pad.BIND_BUTTON .. "R3")
    end
end

function Pad.BindAction(spec)
    if not manager() or fight or InCombatLockdown() or type(spec) ~= "table" then return false end
    -- What to put: picked up onto the cursor, or (spec.action) one of the game's
    -- commands, which only an extra button can take.
    if type(spec.pickup) ~= "function" and type(spec.action) ~= "table" then return false end
    if not Pad.SlotOf(1, 1, 1) then return false end
    buildBind()
    wanted, page = spec, barPage()
    promptOwner = Pad.focused
    if not promptOwner or promptOwner.padPopup then
        promptOwner = lostWindow and lostWindow:IsShown() and lostWindow or nil
    end
    -- The window's own buttons wait under the prompt.
    if keys then ClearOverrideBindings(keys) end
    Pad.FreeSides()
    Pad.PromptKeys()
    local p = prompt()
    -- The row's tooltip would sit over the prompt (tooltips draw above everything).
    if GameTooltip then GameTooltip:Hide() end
    if spec.icon then p.icon:SetTexture(spec.icon) end
    p.name:SetText(spec.name or "")
    DUI.Style.InkText(p.name, "VALUE")
    Pad.prompt = p
    clearing, wheelFill, wheelKey = false, nil, nil
    paintMode()
    p.gone = nil
    local M = DUI.Motion
    M.Fade(p, p:IsShown() and p:GetAlpha() or 0, 1, M.FAST)
    p:Show()
    paintBar()
    Pad.ShowHints(p)
    return true
end

-- ---------------------------------------------------------------- the game's collections
-- The game's mount, toy and pet journals have no Bind on the controller. Y on a
-- collected mount, toy or pet there brings up the bind prompt, as the Bind on Y
-- does in the bags and the spellbook.
Pad.COLLECTION_BIND = "DaylightUIPadCollectionBind"
Pad.COLLECTION_POLL = 0.1   -- seconds between two looks at the stop

local function inCollections(b)
    local journal = _G.CollectionsJournal
    local f = b
    while journal and type(f) == "table" and type(f.GetParent) == "function" do
        if f == journal then return true end
        f = f:GetParent()
    end
    return false
end

-- What the bind prompt puts on for a stop in the game's collections, or nil.
function Pad.CollectionSpec(b)
    if type(b) ~= "table" or not inCollections(b) then return nil end
    local row = b
    -- A mount row's icon is a button of its own, under the row.
    if row.index == nil and row.itemID == nil and row.petID == nil then row = row:GetParent() end
    local J, T, P = C_MountJournal, C_ToyBox, C_PetJournal
    if type(row.index) == "number" and type(row.spellID) == "number" and row.spellID > 0
        and type(J) == "table" and type(J.GetDisplayedMountInfo) == "function" then
        local name, _, icon, _, _, _, _, _, _, _, collected = J.GetDisplayedMountInfo(row.index)
        if not collected then return nil end
        local index = row.index
        return { icon = icon, name = name, pickup = function() J.Pickup(index) end }
    end
    if type(row.itemID) == "number" and type(T) == "table" and type(T.PickupToyBoxItem) == "function" then
        local id = row.itemID
        if type(PlayerHasToy) == "function" and not PlayerHasToy(id) then return nil end
        local _, name, icon
        if type(T.GetToyInfo) == "function" then _, name, icon = T.GetToyInfo(id) end
        return { icon = icon, name = name, pickup = function() T.PickupToyBoxItem(id) end }
    end
    if type(row.petID) == "string" and type(P) == "table" and type(P.PickupPet) == "function" then
        local id = row.petID
        local custom, petName, icon
        if type(P.GetPetInfoByPetID) == "function" then
            local _
            _, custom, _, _, _, _, _, petName, icon = P.GetPetInfoByPetID(id)
        end
        return { icon = icon, name = custom or petName, pickup = function() P.PickupPet(id) end }
    end
    return nil
end

local collOwner, collBound
-- The hint bar's owner while Y is ours there: says Y binds, under the journal, as
-- the bags' and the spellbook's hints say it.
local collHints = {
    padHints = function()
        return { { { keyOf("Y") }, CONTEXT_ACTION_LABEL_BIND_TO_GAMEPAD_ACTION_BAR or L["Bind"] } }
    end,
    padHintsPlace = function(h)
        local journal = _G.CollectionsJournal
        if journal then h:SetPoint("TOP", journal, "BOTTOM", 0, -Pad.HINT_GAP) end
    end,
}
Pad.CollectionHints = collHints
local function collHintsShown(on)
    if on then
        if not Pad.focused then Pad.ShowHints(collHints) end
    elseif Pad.hints and Pad.hints.owner == collHints then
        Pad.HideHints()
    end
end
-- Y is ours while the stop is something the prompt can put on, else the game's.
-- force: set again, after the game set its own keys for the window.
local function collectionKey(force)
    if not collOwner or InCombatLockdown() then return end
    local journal = _G.CollectionsJournal
    local want = Pad.On() and not Pad.prompt and type(journal) == "table" and journal:IsShown()
        and Pad.CollectionSpec(stop()) ~= nil or false
    if want == collBound and not (force and want) then return end
    collBound = want
    ClearOverrideBindings(collOwner)
    if want then SetOverrideBindingClick(collOwner, true, keyOf("Y"), Pad.COLLECTION_BIND) end
    collHintsShown(want)
end
Pad.CollectionKey = collectionKey

local function buildCollections()
    if collOwner then return end
    collOwner = CreateFrame("Frame", nil, UIParent)
    Pad.CollectionPoll = collOwner
    local b = CreateFrame("Button", Pad.COLLECTION_BIND, UIParent)
    b:RegisterForClicks("AnyDown")
    b:SetScript("OnClick", function()
        local spec = Pad.CollectionSpec(stop())
        if not spec or InCombatLockdown() then return end
        collBound = false
        ClearOverrideBindings(collOwner)
        collHintsShown(false)
        Pad.BindAction(spec)
    end)
    -- The poll runs only while the journal is open: hidden otherwise, it costs
    -- nothing. It looks once more after the journal closes, to give Y back.
    collOwner:Hide()
    local waited = 0
    collOwner:SetScript("OnUpdate", function(self, dt)
        waited = waited + (dt or 0)
        if waited < Pad.COLLECTION_POLL then return end
        waited = 0
        DUI.SafeCall(collectionKey)
        local journal = _G.CollectionsJournal
        if not (type(journal) == "table" and journal:IsShown()) then self:Hide() end
    end)
    -- The journal is loaded on demand: watch it once it exists.
    local watched
    local function watchJournal()
        local journal = _G.CollectionsJournal
        if type(journal) ~= "table" then return end
        if not watched and type(journal.HookScript) == "function" then
            watched = true
            journal:HookScript("OnShow", function() collOwner:Show() end)
            journal:HookScript("OnHide", function() collOwner:Show() end)
            -- When the journal gets the D-pad the game sets its own keys after
            -- ours: Y goes back on top, since the keys set last win.
            if type(EventRegistry) == "table" and EventRegistry.RegisterCallback then
                DUI.SafeCall(EventRegistry.RegisterCallback, EventRegistry, "Gamepad.RefreshFrameFocus", function()
                    DUI.SafeCall(collectionKey, true)
                end, collOwner)
            end
        end
        if journal:IsShown() then collOwner:Show() end
    end
    Pad.WatchCollections = watchJournal
    watchJournal()
    DUI.RegisterEvent("ADDON_LOADED", function() DUI.SafeCall(watchJournal) end)
    -- A fight: give Y back while that is still allowed.
    DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function()
        if collBound then collBound = false; ClearOverrideBindings(collOwner); collHintsShown(false) end
    end)
end
DUI.On("Login", function() DUI.SafeCall(buildCollections) end)

-- Closes the prompt; placed says it put the action on a slot, which stays in
-- view a moment so the player sees where it went.
function Pad.EndBind(placed)
    local p = Pad.prompt
    if not p then return end
    if wheelFill and Pad.Extra and Pad.Extra.WheelClose then Pad.Extra.WheelClose() end
    Pad.prompt, wanted, promptOwner, clearing, wheelFill, wheelKey = nil, nil, nil, false, nil, nil
    if bindOwner and not InCombatLockdown() then ClearOverrideBindings(bindOwner) end
    if extraOn() and Pad.Extra.Rebind then DUI.SafeCall(Pad.Extra.Rebind) end   -- L3 and R3 back on theirs
    if DUI.Sound then DUI.Sound.Play(placed and "snap" or "close") end
    p.gone = true
    local wait = placed and Pad.PROMPT_HOLD or 0
    DUI.Motion.Fade(p, 1, 0, DUI.Motion.FAST, wait)
    C_Timer.After(wait + DUI.Motion.FAST, function() if p.gone then p.gone = nil; p:Hide() end end)
    local f = Pad.focused
    if f and not fight and not InCombatLockdown() then
        bind(f)
        Pad.ShowHints(f)
    else
        Pad.HideHints()
    end
end

-- The right stick scrolls a window's list, as the game sets one for each of
-- its windows (SetScrollFrameForFrame): frame.padScroll, else the biggest
-- visible scroll frame in it (the page's list).
function Pad.FindScroll(f)
    local best, area = nil, 0
    local function walk(frame)
        if not frame:IsVisible() then return end
        if frame:IsObjectType("ScrollFrame") then
            local w, h = frame:GetWidth(), frame:GetHeight()
            local a = (type(w) == "number" and type(h) == "number") and w * h or 0
            if not best or a > area then best, area = frame, a end
        end
        for _, child in ipairs({ frame:GetChildren() }) do walk(child) end
    end
    walk(f)
    return best
end

-- A taken box (the quest journal over the map): the game's window around it
-- has the D-pad, and the game points the right stick at its own list, which the
-- box covers. The stick goes to the box's page in view instead, set again
-- whenever the game set its own (it does on every focus and page).
takenScroll = function()
    local t, nav = Pad.taken, _G.SmartNavigation
    if not t or Pad.focused or fight or InCombatLockdown() or not t:IsVisible() then return end
    if type(nav) ~= "table" or not nav.SetScrollFrameForFrame then return end
    local active = type(nav.activeInfo) == "table" and nav.activeInfo or nil
    if not (active and active.frame) then return end
    local want = t.padScroll or Pad.FindScroll(t)
    if want and active.currentScrollFrame ~= want then nav:SetScrollFrameForFrame(active.frame, want) end
end
Pad.TakenScroll = takenScroll

-- A taken box that lies over a game window without being part of it (f.padHost).
-- The game only finds stops inside its own window, so Daylight UI wires the
-- box's stops to each other with the game's jump targets and puts the D-pad on
-- them. f.padHost() returns the game window while its D-pad belongs in the box,
-- else nil; f.padReveal(stop) scrolls to a stop the D-pad lands on.

local function takesPad(b)
    if b.smartNavigationIgnoredContainerFrame then return false end
    return b:IsObjectType("Button") or b:IsObjectType("EditBox") or b.smartNavigationCanFocus == true
        or b:GetScript("OnMouseUp") ~= nil or b:GetScript("OnMouseDown") ~= nil
end

-- The box's stops: { frame, x, y, half its height, the scroll frame it's in }.
local function boxStops(f)
    local out = {}
    local function walk(frame, scroll)
        for _, c in ipairs({ frame:GetChildren() }) do
            if c:IsVisible() and not c.smartNavigationIgnored and not c.smartNavigationIgnoredDontPropagate then
                if takesPad(c) then
                    local x, y = c:GetCenter()
                    if x and y then out[#out + 1] = { b = c, x = x, y = y, half = (c:GetHeight() or 0) / 2, scroll = scroll } end
                end
                walk(c, c:IsObjectType("ScrollFrame") and c or scroll)
            end
        end
    end
    walk(f)
    return out
end

local function inView(s)
    if not s.scroll then return true end
    local top, bottom = s.scroll:GetTop(), s.scroll:GetBottom()
    return not (top and bottom) or (s.y < top and s.y > bottom)
end

-- The stop dir (1 up, -1 down) of s: the next row, nearest across. A list keeps
-- to its own rows first; past its end come the pieces around it, and from those
-- the list's near end, wherever it's scrolled to.
Pad.SAME_ROW = 4
local function rowBeside(stops, s, dir)
    local best, by, bx
    local function try(want, y)
        for _, o in ipairs(stops) do
            if o ~= s and want(o) then
                local dy, dx = y(o), math.abs(o.x - s.x)
                if dy > Pad.SAME_ROW and (not best or dy < by - Pad.SAME_ROW or (dy <= by + Pad.SAME_ROW and dx < bx)) then
                    best, by, bx = o, dy, dx
                end
            end
        end
    end
    try(function(o) return o.scroll == s.scroll end, function(o) return (o.y - s.y) * dir end)
    if best then return best end
    if s.scroll then
        local _, middle = s.scroll:GetCenter()
        if middle then try(function(o) return not o.scroll end, function(o) return (o.y - middle) * dir end) end
        return best
    end
    local edge
    for _, o in ipairs(stops) do
        local _, middle
        if o.scroll and o.scroll ~= s.scroll then _, middle = o.scroll:GetCenter() end
        if middle and (middle - s.y) * dir > 0 and (not edge or (edge.y - o.y) * dir > 0) then edge = o end
    end
    return edge
end

local function stopRight(stops, s)
    local best
    for _, o in ipairs(stops) do
        if o.scroll == s.scroll and o.x > s.x + 1 and math.abs(o.y - s.y) <= math.max(o.half, s.half)
            and (not best or o.x < best.x) then best = o end
    end
    return best
end

local function jumpTo(b, name, dir, target)
    b.padJumps = b.padJumps or {}
    if b.padJumps[name] == target then return end
    b.padJumps[name] = target
    if target then SmartNavigation_AddJumpNavigationOverride(b, dir, target)
    else SmartNavigation_ClearJumpNavigationOverridesInDirection(b, dir) end
end

-- The wires are set ahead for every stop, never as the D-pad moves: the game
-- takes none in a fight, and these keep working through one.
local function wireBox(f, stops)
    local D = SMART_NAV_INPUT_DIRECTION
    if type(D) ~= "table" or type(SmartNavigation_AddJumpNavigationOverride) ~= "function"
        or type(SmartNavigation_ClearJumpNavigationOverridesInDirection) ~= "function" then return end
    for _, s in ipairs(stops) do
        local up, down, right = rowBeside(stops, s, 1), rowBeside(stops, s, -1), stopRight(stops, s)
        jumpTo(s.b, "up", D.UP, up and up.b)
        jumpTo(s.b, "down", D.DOWN, down and down.b)
        jumpTo(s.b, "right", D.RIGHT, right and right.b)
        if f.padReveal and not s.b.padReveals then
            s.b.padReveals = true
            local before = s.b.OnSmartNavSelect
            s.b.OnSmartNavSelect = function(self)
                if before then before(self) end
                f.padReveal(self)
            end
        end
    end
end

-- Keeps the D-pad on one of the box's stops while it belongs there. rewire: the
-- box changed what it shows. aim: the stop to go to.
local function takenStop(rewire, aim)
    local t, nav = Pad.taken, _G.SmartNavigation
    if not (t and t.padHost) or Pad.focused or Pad.prompt or fight or InCombatLockdown() or not t:IsVisible() then return end
    if type(nav) ~= "table" or not (nav.SetTargetButtonForFrame and nav.GetActiveFrame) then return end
    local at = stop()
    local stops
    if rewire then
        stops = boxStops(t)
        wireBox(t, stops)
    end
    local host = t.padHost()
    if not host or nav.isCursorSuspended or nav:GetActiveFrame() ~= host then return end
    if not aim and at and at == t.padLast and not rewire and at:IsVisible() then
        local p = at:GetParent()
        while p and p ~= t and not p:IsObjectType("ScrollFrame") do p = p:GetParent() end
        local _, y = at:GetCenter()
        if p == t or not (p and y) or inView({ scroll = p, y = y }) then return end
    end
    stops = stops or boxStops(t)
    local pick, near
    local _, wantY
    if at and at:IsVisible() then _, wantY = at:GetCenter() end
    for _, s in ipairs(stops) do
        if s.b == aim then pick = s; break end
    end
    if not pick then
        for _, want in ipairs({ at or false, t.padLast or false }) do
            for _, s in ipairs(stops) do
                if s.b == want and inView(s) then pick = pick or s end
            end
        end
    end
    if not pick then
        -- The stop is gone or scrolled away: the nearest one in view, else the top one.
        for _, s in ipairs(stops) do
            if s.scroll and inView(s) then
                local d = wantY and math.abs(s.y - wantY) or -s.y
                if not pick or d < near then pick, near = s, d end
            end
        end
        pick = pick or stops[1]
    end
    if not pick then return end
    -- Told again though the D-pad is on it: the game comes back here from the
    -- other half of its window.
    if t.padLast ~= pick.b or at ~= pick.b then
        t.padLast = pick.b
        nav:SetTargetButtonForFrame(host, pick.b)
    end
end

-- After a window shows another page, the stick follows its list.
function Pad.Scrolls(f)
    if Pad.focused == f then f.padSearch, f.padFoot = Pad.FindParts(f) end
    local nav = _G.SmartNavigation
    if Pad.focused ~= f or fight or InCombatLockdown() or type(nav) ~= "table" or not nav.SetScrollFrameForFrame then return end
    nav:SetScrollFrameForFrame(f, f.padScroll or Pad.FindScroll(f))
end

-- The search box (W.Input with search) and footer (Parts.Footer) on the
-- window's page in view, found once per page so the hints don't walk the
-- window every time.
function Pad.FindParts(f)
    local search, foot
    local function walk(frame)
        if (search and foot) or not frame:IsVisible() then return end
        if frame.isSearch then search = search or frame end
        if frame.padFooter then foot = foot or frame.padFooter end
        for _, child in ipairs({ frame:GetChildren() }) do walk(child) end
    end
    walk(f)
    return search, foot
end

Pad.TakenStop = takenStop

local function focusGained(self)
    -- Back from the menu a prompt was picked in: the prompt keeps the keys
    -- (EndBind gives the window its own when the prompt ends).
    local keep = Pad.prompt and self == promptOwner
    if Pad.prompt and not keep then Pad.EndBind() end
    Pad.focused = self
    -- A piece may show something while the D-pad is in it (frame.padOnFocus(on)).
    if self.padOnFocus then DUI.SafeCall(self.padOnFocus, true) end
    Pad.Scrolls(self)
    if not watching then
        watching = true
        C_Timer.After(Pad.HINT_EVERY, watchHints)
    end
    if not keep and not InCombatLockdown() then bind(self) end
    Pad.ShowHints(keep and Pad.prompt or self)
    if self.padFirst and not Pad.aimed[self] then
        Pad.aimed[self] = true
        Pad.Settle(self.padFirst())
    else
        Pad.Settle()
    end
end

-- A Daylight UI box the game gives the controller to by itself (the quest
-- journal, which the game focuses through its world map): its hints show and
-- its keys bind while it's taken, then whichever window has the focus gets them
-- back. f is a Daylight UI frame with padHints and, if it binds any, padKeys /
-- padTabs; f.padHintsPlace places the bar.
function Pad.Take(f)
    if not manager() or fight or InCombatLockdown() or Pad.prompt then return end
    Pad.taken = f
    if not watching then
        watching = true
        C_Timer.After(Pad.HINT_EVERY, watchHints)
    end
    if Pad.focused then return end   -- a Daylight UI window with the D-pad wins; it's bound on focus lost
    bind(f)
    Pad.ShowHints(f)
    takenScroll()
    Pad.Settle()
end

function Pad.Release(f)
    if Pad.taken ~= f then return end
    Pad.taken = nil
    f.padLast = nil
    if InCombatLockdown() then
        -- Bindings can't change until the fight ends, but the bar can go now.
        Pad.HideHints()
        DUI.AfterCombat(function()
            if not Pad.focused and not Pad.taken then unbind() end
        end, "pad:release")
        return
    end
    unbind()
    local w = Pad.focused
    if w and not fight then
        bind(w)
        Pad.ShowHints(w)
    else
        Pad.HideHints()
    end
end

local function focusLost(self)
    if Pad.focused ~= self then return end
    Pad.focused = nil
    if self.padOnFocus then DUI.SafeCall(self.padOnFocus, false) end
    if Pad.prompt and self.padPopup then
        -- The menu the prompt was picked in, closing: the prompt stays.
        if not InCombatLockdown() then unbind() end
        return
    end
    lost, lostAt = self, GetTime()
    if not self.padPopup then lostWindow = self end
    if Pad.prompt then Pad.EndBind() end
    if not InCombatLockdown() then unbind() end
    local t = Pad.taken
    if t and not fight and not InCombatLockdown() then
        bind(t)
        return Pad.ShowHints(t)
    end
    Pad.HideHints()
end

-- Telling the game

-- focus: a padSecond frame takes the focus anyway (synced after a fight with
-- no other Daylight UI window open, so the controller can reach it).
local function sync(frame, focus)
    local m = manager()
    if not m or fight then return end
    if InCombatLockdown() then
        DUI.AfterCombat(function() sync(frame, focus) end, frame)
        return
    end
    local open = frame:IsShown()
    if open == (told[frame] == true) then return end
    told[frame] = open or nil
    if not open then
        Pad.aimed[frame] = nil
        m:FrameHidden(frame)
    elseif frame.padSecond and not focus and m.GetActiveFrame and m:GetActiveFrame() then
        m:FrameShown(frame, nil, false)
    else
        m:FrameShown(frame)
    end
    if open and next(forgetting) then
        local waiting = {}
        for f in pairs(forgetting) do waiting[#waiting + 1] = f end
        for _, f in ipairs(waiting) do Pad.Forget(f) end
    end
end

-- A Daylight UI window starting to close tells the game at once, through its
-- wrapped call, while it's still shown. The game's navigation frame sits in
-- the window it serves: hidden along with it by its Hide, its OnHide switches
-- the controller's bindings as if Daylight UI had, and the game then refuses
-- its own protected call (SetPreferredGamepadInteractTarget). Pad.Returning
-- tells it again when a closing window is caught and reopened mid-fade.
function Pad.Leaving(frame)
    if not followed[frame] or not told[frame] then return end
    local m = manager()
    if not m or fight or InCombatLockdown() then return end
    told[frame] = nil
    Pad.aimed[frame] = nil
    m:FrameHidden(frame)
end

function Pad.Returning(frame)
    if followed[frame] and frame:IsShown() then sync(frame) end
end

function Pad.Follow(frame, close, manual)
    followed[frame] = true
    manualFollow[frame] = manual and true or nil
    if close then
        frame.SmartNavigationCloseHandler = function() close(); return true end
    end
    frame.FocusGamepad, frame.UnfocusGamepad = focusGained, focusLost
    -- A HUD element can stay visible without taking focus until its shortcut
    -- is used. It must still use the same focus and release machinery as a window.
    if manual then return end
    -- One frame later, because a game window Daylight UI replaces opens in the same moment
    -- and the D-pad goes to whichever was announced last.
    frame:HookScript("OnShow", function(self) C_Timer.After(0, function() sync(self) end) end)
    frame:HookScript("OnHide", function(self) sync(self) end)
    if frame:IsShown() then sync(frame) end
end

-- Whether frame is one of Daylight UI's windows the game is kept informed about.
function Pad.Followed(frame) return frame ~= nil and followed[frame] == true end

-- Puts a HUD piece on the list next to the window that has the D-pad, without
-- taking it (frame.padSecond), so LT and RT reach it. Only while a window has
-- the D-pad: listed while the player is running, it would take it.
function Pad.ListBeside(frame)
    local m = manager()
    if not m or m.isUIFocused ~= true or not followed[frame] or told[frame] then return end
    if fight or InCombatLockdown() or not frame:IsShown() then return end
    sync(frame)
end

function Pad.FocusManual(frame)
    local m = manager()
    if not followed[frame] or not frame:IsShown() or fight or InCombatLockdown() or not m then return false end
    -- The game may have dropped the frame without telling us (its menu or HUD
    -- mode hides every listed frame): start over rather than trust `told`.
    if told[frame] and type(m.shownFrames) == "table" then
        local listed = false
        for _, f in ipairs(m.shownFrames) do if f == frame then listed = true; break end end
        if not listed then told[frame] = nil; Pad.aimed[frame] = nil end
    end
    if told[frame] then
        if m.isUIFocused and m.GetActiveFrame and m:GetActiveFrame() == frame then return true end
        -- Listed but not focused. Only the game's wrapped calls may move focus
        -- (its FocusFrame isn't wrapped: called from here the game refuses its
        -- own SetPreferredGamepadInteractTarget), so take it off and announce it
        -- again, but only while another shown window keeps the list from
        -- emptying (see `drop`). Otherwise the game already focuses it itself.
        local other = false
        if type(m.shownFrames) == "table" then
            for _, f in ipairs(m.shownFrames) do
                if f ~= frame and type(f) == "table" and f.IsShown and f:IsShown() then other = true; break end
            end
        end
        if not other then return true end
        told[frame] = nil
        Pad.aimed[frame] = nil
        m:FrameHidden(frame)
    end
    sync(frame, true)
    return told[frame] == true
end

-- Daylight UI's pieces on the screen that aren't windows (the missing-buffs row,
-- the info panel, the tracked recipes), in the game's controller mode (Pad.Features).
-- The game's Select ("focus the interface") finds nothing to focus while no
-- window is open; then it gives the first piece that has something to click
-- the D-pad, and on a piece Select goes to the next one, after the last back
-- to the game. Each piece is Pad.Follow(frame, close, true) first.
-- Pad.HudAdd(frame, available, order) adds one (available() says it has
-- something now; lower orders come first: Pad.HUD_ORDER); Pad.HudChanged()
-- after a piece's content changes. The leader tools
-- keep Select while their tab shows (Leader.lua), and their card then joins
-- the round: on the card Select goes on to the first piece, and after the
-- last piece back to the game, where Select opens the card again. Not in a
-- fight (bindings can't change then). With mouse and keyboard: Select stays
-- the game's.
Pad.HUD_NEXT = "DaylightUIPadHudNext"
Pad.HUD_ORDER = { invite = 1, reminders = 10, infopanel = 50, meter = 51, recipes = 60 }
local hud = {}         -- { frame, available } in Select's order
local hudBind, hudBound = nil, false

local function hudOn()
    return Pad.Features() and not InCombatLockdown() and not fight
end

local function hudAvailable(e)
    if not e.frame:IsShown() then return false end
    local ok, has = DUI.SafeReturn(e.available)
    return ok and has == true
end

local function hudIndexOf(frame)
    for i, e in ipairs(hud) do if e.frame == frame then return i end end
end

-- The next piece after `from` (an index, or 0) that has something to click.
local function hudAfter(from)
    for i = from + 1, #hud do
        if hudAvailable(hud[i]) then return hud[i].frame end
    end
end

-- The leader tools' card (DaylightUI_UnitFrames' Leader.lua), when it's up.
local function leaderCard()
    local card = _G.DaylightUILeaderCard
    return card and card:IsShown() and card or nil
end

-- A game popup waiting for the D-pad: one the game lists without focusing it
-- (skipGamepadAutoFocus, such as someone asking to join the group). From the
-- game, the game's own Select goes to it; on the leader card or a piece,
-- Select goes to it before going on.
local function popupWaiting(m)
    local handler = type(GamepadMode) == "table" and GamepadMode.PopupHandler or nil
    local popups = type(handler) == "table" and handler.visiblePopups or nil
    if type(popups) ~= "table" or type(m.shownFrames) ~= "table" then return nil end
    for _, p in ipairs(popups) do
        if type(p) == "table" and p.IsShown and p:IsShown() then
            for _, f in ipairs(m.shownFrames) do
                if f == p then return p end
            end
        end
    end
end

function Pad.HudNext()
    if not hudOn() then return end
    local m = manager()
    if not m then return end
    local card = leaderCard()
    local cur = Pad.focused
    if cur and (cur == card or hudIndexOf(cur)) and popupWaiting(m) then
        -- Letting go of the card or piece: the game focuses what's left on its list, the popup.
        Pad.Leaving(cur)
        if cur == card and card.SmartNavigationCloseHandler then card.SmartNavigationCloseHandler() end
        Pad.HudChanged()
        return
    end
    if card and Pad.focused == card then
        -- From the leader card on to the first piece: the card closes as B closes it.
        local close = card.SmartNavigationCloseHandler
        if close then close() end
        local first = hudAfter(0)
        if first then Pad.FocusManual(first) end
        Pad.HudChanged()
        return
    end
    local at = Pad.focused and hudIndexOf(Pad.focused) or 0
    local cur = at > 0 and hud[at].frame or nil
    local nextFrame = hudAfter(at)
    if cur then Pad.Leaving(cur) end
    if nextFrame then Pad.FocusManual(nextFrame) end
    Pad.HudChanged()
end

-- Select on the leader card, added once the card is there: Next while a
-- piece has something or a game popup waits, else nothing (the game's own
-- Select, as before).
local leaderKey
local function hudLeader()
    local card = _G.DaylightUILeaderCard
    if not card or leaderKey == card then return end
    leaderKey = card
    card.padKeys = card.padKeys or {}
    table.insert(card.padKeys, { key = "MENU_LEFT", follow = true, label = function() return NEXT or DUI.L["Next"] end,
        when = function()
            local m = manager()
            return hudOn() and (hudAfter(0) ~= nil or (m ~= nil and popupWaiting(m) ~= nil))
        end,
        run = function() Pad.HudNext() end })
end

-- The game's raid manager, which Daylight UI keeps out of sight (Blizzard.lua). In a group
-- the game's own Select binding opens it, and listed unseen it would take Select away from
-- Daylight UI's pieces, so that press goes where Daylight UI's Select would have sent it.
-- The manager comes off the list only once that window is on it (emptying the list makes
-- the game call SetPreferredGamepadInteractTarget, refused from addon code), and never in a fight.
local function raidManager()
    local crfm = _G.CompactRaidFrameManager
    if type(crfm) == "table" and crfm.IsVisible and not crfm:IsVisible() then return crfm end
end

local function listed(m, frame)
    for _, f in ipairs(type(m.shownFrames) == "table" and m.shownFrames or {}) do
        if f == frame then return true end
    end
    return false
end

-- The unseen manager when it's the only window on the game's list.
local function aloneRaidManager(m)
    local crfm, list = raidManager(), m and m.shownFrames
    if not crfm or type(list) ~= "table" or #list == 0 then return nil end
    for _, f in ipairs(list) do if f ~= crfm then return nil end end
    return crfm
end

-- Off the list only while another shown window is on it.
local function dropRaidManager(m, crfm)
    if not listed(m, crfm) then return false end
    for _, f in ipairs(m.shownFrames) do
        if f ~= crfm and type(f) == "table" and f.IsShown and f:IsShown() then
            m:FrameHidden(crfm)
            return true
        end
    end
    return false
end

-- Daylight UI's Select for a press the manager took: the leader card when its tab
-- shows, else the next piece. The manager comes off the list a frame later
-- (Pad.HudChanged), once that window is on it.
local function raidSelect()
    local tab, card = _G.DaylightUILeaderTab, _G.DaylightUILeaderCard
    if tab and tab:IsShown() and not (card and card:IsShown()) then
        tab:Click()
    else
        Pad.HudNext()
    end
    Pad.HudChanged()
end

local function raidManagerOpened()
    if not Pad.Features() or not raidManager() then return end
    C_Timer.After(0, function()
        local m, crfm = manager(), raidManager()
        if not m or not crfm or InCombatLockdown() or fight or not listed(m, crfm) then return end
        raidSelect()
    end)
end

function Pad.HudChanged()
    -- One left on the list some other way (opened in a fight) goes once the game is done.
    local gm, crfm = manager(), raidManager()
    local nowListed = (gm and crfm and listed(gm, crfm)) and true or false
    if InCombatLockdown() or fight then
        raidListed = nil
    else
        -- Newly listed out of a fight: a Select press the game's own binding took.
        if nowListed and raidListed == false then raidManagerOpened() end
        raidListed = nowListed
    end
    if nowListed and Pad.Features() and not InCombatLockdown() and not fight then
        C_Timer.After(0, function()
            local m2, crfm2 = manager(), raidManager()
            if m2 and crfm2 and not InCombatLockdown() and not fight then
                if dropRaidManager(m2, crfm2) then Pad.HudChanged() end
            end
        end)
    end
    if not hudBind or InCombatLockdown() then return end
    hudLeader()
    local card = leaderCard()
    if card and Pad.focused == card then Pad.Refresh(card) end
    local m = manager()
    -- A listed piece with nothing left to click lets go (the game would focus it empty later).
    if m then
        for _, e in ipairs(hud) do
            if told[e.frame] and not hudAvailable(e) then Pad.Leaving(e.frame) end
        end
    end
    local leader = _G.DaylightUILeaderTab
    local leaderUp = leader and leader:IsShown()
    local want = m ~= nil and hudOn() and type(m.shownFrames) == "table" and (
        (#m.shownFrames == 0 and not leaderUp and hudAfter(0) ~= nil)
        -- The unseen raid manager alone on the list (left there by a fight): the
        -- leader tab's own Select is off then, so this one takes the press for both.
        or (aloneRaidManager(m) ~= nil and (leaderUp or hudAfter(0) ~= nil)))
    if want == hudBound then return end
    hudBound = want
    if want then
        SetOverrideBindingClick(hudBind, true, keyOf("MENU_LEFT"), Pad.HUD_NEXT)
    else
        ClearOverrideBindings(hudBind)
    end
end

-- Whether Select is bound to the first piece now (tests).
function Pad.HudBound() return hudBound end

function Pad.HudAdd(frame, available, order)
    if not hudBind then
        hudBind = CreateFrame("Frame")
        local b = CreateFrame("Button", Pad.HUD_NEXT, UIParent)
        b:Hide()
        b:SetScript("OnClick", function()
            if aloneRaidManager(manager()) then raidSelect() else Pad.HudNext() end
        end)
        if EventRegistry and EventRegistry.RegisterCallback then
            DUI.SafeCall(EventRegistry.RegisterCallback, EventRegistry, "Gamepad.RefreshFrameFocus", Pad.HudChanged, hud)
        end
        DUI.RegisterEvent("PLAYER_REGEN_ENABLED", Pad.HudChanged)
        DUI.RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION", function() C_Timer.After(0, Pad.HudChanged) end)
    end
    hud[#hud + 1] = { frame = frame, available = available, order = order or 100, n = #hud + 1 }
    table.sort(hud, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.n < b.n
    end)
    -- On a piece, Select goes on to the next (a key of its own, shown in its hints).
    frame.padKeys = frame.padKeys or {}
    table.insert(frame.padKeys, { key = "MENU_LEFT", label = function()
        local i = hudIndexOf(frame)
        return (i and hudAfter(i)) and (NEXT or DUI.L["Next"]) or (BACK or DUI.L["Back"])
    end, run = function() Pad.HudNext() end })
    Pad.HudChanged()
end

-- Waits for the fight to end (`takeBack`), each frame's latest request
-- replacing the previous one. Not DUI.AfterCombat, which runs at once when
-- there's no lockdown: the fight is handed back before lockdown starts, so
-- the request would keep calling itself forever.
local waiting = {}

local function later(fn, frame)
    if InCombatLockdown() or fight then
        waiting[frame] = fn
        return true
    end
end

-- A window changed a lot at once, so the game finds its stops again. Only for
-- a window it knows is open (asking about another makes it start following it).
function Pad.Rescan(frame)
    local nav = _G.SmartNavigation
    if not manager() or not told[frame] or fight or InCombatLockdown() then return end
    if type(nav) == "table" and nav.RefreshButtonGroups then nav:RefreshButtonGroups(frame) end
end

-- Takes a parked game window off the game's list, but only while another shown
-- window is on it. Emptying the list sends the game's controller bindings back
-- to its core set, and the game's own listener for that makes a protected call
-- that is refused when addon code started it. Returns false when it has to wait.
local function drop(m, frame)
    local list = m.shownFrames
    if type(list) ~= "table" then
        m:FrameHidden(frame)
        return true
    end
    local listed, other = false, false
    for _, f in ipairs(list) do
        if f == frame then
            listed = true
        elseif type(f) == "table" and f.IsShown and f:IsShown() then
            other = true
        end
    end
    if not listed then return true end
    if not other then return false end
    m:FrameHidden(frame)
    return true
end

-- A parked game window that's still shown goes back on the list, with focus,
-- every time the game opens a page in it (a quest's reward page).
function Pad.KeepOff(frame)
    local m = manager()
    if not m or fight or InCombatLockdown() or type(m.shownFrames) ~= "table" then return end
    drop(m, frame)
end

local settling, aimAt

local function settle()
    settling = nil
    local nav, f = _G.SmartNavigation, Pad.focused
    if not f then
        if not (Pad.taken and Pad.taken.padHost) then return end -- aimAt waits for focus
        local aim = aimAt
        aimAt = nil
        return takenStop(true, aim)
    end
    local aim = aimAt
    aimAt = nil
    if fight or InCombatLockdown() or type(nav) ~= "table" or not nav.RefreshButtonGroups then return end
    nav:RefreshButtonGroups(f)
    if aim and aim:IsVisible() then
        nav:SetTargetButtonForFrame(f, aim)
    else
        local b = nav.GetCurrentButton and nav:GetCurrentButton()
        if b and not b:IsVisible() then
            -- A window can name a better stop than its top left: in the options
            -- window that is the page list, and landing on its first entry
            -- shows the Home page (a setting that redraws its rows sent the
            -- player there).
            local back, up = nil, b
            while type(up) == "table" and not back do
                if type(up.padFallback) == "function" then back = up.padFallback() end
                up = up.GetParent and up:GetParent() or nil
            end
            if type(back) == "table" and back:IsVisible() then
                nav:SetTargetButtonForFrame(f, back)
            else
                nav:SelectTopLeftButton()
            end
        end
    end
end

-- Puts the D-pad on b now, in whichever window has it (the game's own call for
-- this, SetTargetButtonForFrame). Out of combat only.
function Pad.Aim(b)
    local nav = _G.SmartNavigation
    if not manager() or fight or InCombatLockdown() or type(nav) ~= "table"
        or not (nav.SetTargetButtonForFrame and nav.GetActiveFrame) then return end
    local f = nav:GetActiveFrame()
    if f and type(b) == "table" and b:IsVisible() then nav:SetTargetButtonForFrame(f, b) end
end

function Pad.Settle(aim)
    if not manager() then return end
    aimAt = aim or aimAt
    -- The game leaves its quest log when it finds the D-pad on a hidden button,
    -- so a taken box that just hid it moves on at once.
    local at = Pad.taken and not Pad.focused and stop()
    if at and at == Pad.taken.padLast and not at:IsVisible() then takenStop(false, aimAt) end
    if settling then return end
    settling = true
    C_Timer.After(0, settle)
end

function Pad.Forget(frame)
    local m = manager()
    if not m or later(function() Pad.Forget(frame) end, frame) then return end
    forgetting[frame] = (not drop(m, frame)) or nil
end

function Pad.Remember(frame)
    forgetting[frame] = nil
    local m = manager()
    if not m or later(function() Pad.Remember(frame) end, frame) then return end
    if frame:IsShown() then m:FrameShown(frame) end
end

-- A small list over a window (a dropdown) takes the D-pad, and closing it
-- gives the D-pad back to the window it opened from. Not in combat.
-- A popup with keys of its own (frame.padKeys, such as a secure A on a row that
-- casts) binds them while it has the D-pad, as a window does, but only while
-- frame.padWanted() says this opening needs them: other dropdowns stay as they are.
function Pad.Popup(frame, close)
    frame.padPopup = true
    if close then
        frame.SmartNavigationCloseHandler = function() close(); return true end
    end
    if frame.padKeys then
        frame.FocusGamepad = function(self)
            if not self.padWanted or self.padWanted() then focusGained(self) end
        end
        frame.UnfocusGamepad = focusLost
    end
    frame:HookScript("OnShow", function(self)
        local m = manager()
        if not m or fight or InCombatLockdown() then return end
        told[self] = true
        m:HandlePopupShown(self)
    end)
    frame:HookScript("OnHide", function(self)
        local m = manager()
        if not m or not told[self] or InCombatLockdown() then return end
        told[self] = nil
        m:HandlePopupHide(self)
    end)
end

-- The loot window of an item opened from a bag (a clam). The game keeps the
-- controller on the windows when it closes (LootFrameMixin:OnShow turns off
-- ReturnToPlayerControl for loot from an item) but lists it without saying where
-- the focus goes back to (FrameShown, not HandlePopupShown), so it focuses the
-- first window listed by screen spot, not the bag the clam came from. The window
-- that had the focus as the loot opened is listed again as it closes, which gives
-- it the focus back. Only while another window stays listed: emptying the list
-- from addon code is refused. Loot from a corpse hands the controller back to the
-- player, so it's left alone.
local beforeLoot

function Pad.LootOpened(fromItem)
    beforeLoot = nil
    if not fromItem then return end
    local w = Pad.focused
    if not w and lost and lostAt == GetTime() then w = lost end   -- the loot window took it just now
    beforeLoot = w
end

function Pad.LootClosed()
    local w = beforeLoot
    beforeLoot = nil
    local m = manager()
    if not w or not m or fight or InCombatLockdown() or not told[w] or not w:IsShown() then return end
    local list = m.shownFrames
    if type(list) ~= "table" or m.focusedFrame == w then return end
    local listed, other = false, false
    for _, f in ipairs(list) do
        if f == w then listed = true
        elseif type(f) == "table" and f.IsShown and f:IsShown() then other = true end
    end
    if not (listed and other) then return end
    m:FrameHidden(w)
    m:FrameShown(w)
end

DUI.RegisterEvent("LOOT_OPENED", function(_, _, fromItem) Pad.LootOpened(fromItem == true) end)
DUI.RegisterEvent("LOOT_CLOSED", function() Pad.LootClosed() end)

-- Combat

local function combatActive()
    local R, T = C_RestrictedActions, Enum.AddOnRestrictionType
    return type(R) == "table" and T and R.IsAddOnRestrictionActive(T.Combat) == true
end

local relist = {} -- the game's own windows handed back for the fight, still shown

-- Called while the game still listens. Inside the restriction's own event it
-- reports "not active", and PLAYER_REGEN_DISABLED fires before lockdown.
local function handBack()
    if fight then return end
    fight = true
    raidListed = nil
    if Pad.prompt then Pad.EndBind() end
    unbind()
    Pad.HideHints()
    local m = manager()
    if not m or combatActive() then return end
    -- The world map, a game window, would keep the D-pad through the fight. Only
    -- the map: the game's pop-ups would lose where focus returns to, and loot
    -- rolls showing at a pull need the D-pad. And only while another shown
    -- window stays listed: emptying the list from addon code hands the bindings
    -- back to core and the game's own calls (SetPreferredGamepadInteractTarget,
    -- and RunBinding and DescendStop as the map closes later) are refused. A
    -- lone map keeps the D-pad, as with the game's own UI.
    local map, list = _G.WorldMapFrame, m.shownFrames
    if type(map) == "table" and type(list) == "table" and not followed[map] and not forgetting[map] and not told[map] then
        local listed, other = false, false
        for _, f in ipairs(list) do
            if f == map then listed = true
            elseif type(f) == "table" and f.IsShown and f:IsShown() and not told[f] then other = true end
        end
        if listed and other then
            m:FrameHidden(map)
            if map:IsShown() then relist[#relist + 1] = map end
        end
    end
    for frame in pairs(told) do
        told[frame] = nil
        m:FrameHidden(frame)
    end
end

local function takeBack()
    fight = false
    local asked = waiting
    waiting = {}
    for _, fn in pairs(asked) do fn() end
    -- The map first, so a Daylight UI window open across the fight is announced last.
    local back = relist
    relist = {}
    local m = manager()
    if m and not InCombatLockdown() then
        for _, f in ipairs(back) do
            if f:IsShown() and not followed[f] and not forgetting[f] then m:FrameShown(f) end
        end
    end
    -- padSecond frames last, with focus unless another Daylight UI window is open.
    local second = {}
    for frame in pairs(followed) do
        if not manualFollow[frame] then
            if frame.padSecond then second[#second + 1] = frame else sync(frame) end
        end
    end
    for _, frame in ipairs(second) do
        local other = false
        for f in pairs(told) do
            if f ~= frame and followed[f] then other = true; break end
        end
        sync(frame, not other)
    end
    -- A box still taken (the quest journal open through the fight) gets its keys back.
    local t = Pad.taken
    if t and not Pad.focused and not InCombatLockdown() and manager() then
        bind(t)
        Pad.ShowHints(t)
    end
end

DUI.RegisterEvent("PLAYER_REGEN_DISABLED", handBack)
DUI.RegisterEvent("PLAYER_REGEN_ENABLED", takeBack)
DUI.RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", function(_, t, state)
    local T, S = Enum.AddOnRestrictionType, Enum.AddOnRestrictionState
    if t ~= T.Combat then return end
    if state ~= S.Inactive then handBack()
    elseif not InCombatLockdown() then takeBack() end
end)

-- The controller UI was turned on or off with windows open.
DUI.RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION", function()
    for frame in pairs(told) do told[frame] = nil end
    Pad.focused = nil
    if not InCombatLockdown() then
        unbind()
        takeBack()
    end
    DUI.Fire("PadChanged")
end)

-- Whispers and links

-- Daylight UI never opens the game's chat box from its own code. Doing so wrote
-- the game's active and last chat box under Daylight UI's taint, and the game's
-- chat code reads them first every time the box opens, so the taint stayed for
-- the rest of the session: once a reply to a whisperer with a hidden name stuck,
-- every Enter errored in the game's UpdateHeader. With the controller UI on, the
-- pad also stopped working until a reload. So a whisper goes to the Daylight
-- chat's card (DUI.ChatWhisper, when the Chat module can show one) or is typed in
-- Daylight UI's own box and sent from there, and a link goes into a box that's
-- already open or straight to the channel picked. A mouse click on a Whisper
-- control is the game's own instead: it lands on the game's player link laid
-- over the control (Pad.WhisperOver), and the game opens its chat box itself.

-- Whether the game's chat lockdown is on. Nothing an addon sends goes out then,
-- nor does a line the player sends with anything an addon wrote in it.
function Pad.Lockdown()
    local C = C_ChatInfo
    return type(C) == "table" and type(C.InChatMessagingLockdown) == "function" and C.InChatMessagingLockdown() == true
end

-- Chat lockdown holds for a whole battleground, dungeon or raid, and the game
-- refuses whispers sent by addon code meanwhile. Its own chat box still sends
-- them, so Daylight UI's whisper boxes say how, at most once every LOCK_GAP
-- seconds (Enter pressed twice gets one line). True while locked.
Pad.LOCK_GAP = 30
local toldLockedAt
function Pad.ChatLocked()
    if not Pad.Lockdown() then return false end
    local now = GetTime()
    if not toldLockedAt or now - toldLockedAt >= Pad.LOCK_GAP then
        toldLockedAt = now
        DUI.Print(L["Chat is locked here, so Daylight UI can't send this whisper. To whisper now, click their name in chat or type /w in the chat box."])
    end
    return true
end
local locked = Pad.ChatLocked

-- A friend added by character name sits in the Battle.net list, but a Battle.net
-- whisper to them goes nowhere. The game's own SendBNetTell asks the client for the
-- character to whisper instead, and so does Daylight UI.
function Pad.WhisperTarget(who)
    local B = C_BattleNet
    if type(who) ~= "table" or not who.bn or type(B) ~= "table" or type(B.GetDefaultTitleWhisperTarget) ~= "function" then
        return who
    end
    local target = B.GetDefaultTitleWhisperTarget(who.bn)
    if type(target) == "string" and not DUI.IsSecret(target) and target ~= "" then
        return { name = target }
    end
    return who
end

-- A Battle.net whisper. BNSendWhisper is only the game's deprecation fallback,
-- there only while its loadDeprecationFallbacks setting is on, so the current
-- call is used when the old one is missing.
function Pad.SendBNet(id, text)
    if type(BNSendWhisper) == "function" then BNSendWhisper(id, text) return true end
    local B = C_BattleNet
    if type(B) == "table" and type(B.SendWhisper) == "function" then B.SendWhisper(id, text) return true end
    return false
end

-- The whisper box. The question box closes as it's answered, so a line the game
-- won't take from addon code (chat lockdown) opens the box again with the words
-- still in it, as the whisper card keeps them, instead of losing them.
local function whisperBox(who, words)
    -- Up/Down walk the lines you sent, as in the chat box (the Chat module's recall).
    local recall = type(DUI.ChatRecall) == "table" and DUI.ChatRecall or nil
    DUI.Widgets.Prompt(string.format(L["Whisper %s"], who.name), words or "", function(text)
        if locked() then
            whisperBox(who, text)
            return
        end
        if who.bn then
            Pad.SendBNet(who.bn, text)
        else
            C_ChatInfo.SendChatMessage(text, "WHISPER", nil, who.name)
        end
        if recall then DUI.SafeCall(recall.Keep, text) end
    end, { onKey = recall and recall.Key, links = true })
end

-- who = { name = "Name-Realm" } or a Battle.net friend { bn = bnetAccountID,
-- name = their account name }.
function Pad.Whisper(who)
    if type(who) ~= "table" or type(who.name) ~= "string" or who.name == "" then return end
    who = Pad.WhisperTarget(who)
    if not Pad.On() and type(DUI.ChatWhisper) == "function" and DUI.ChatWhisper(who) then return end
    whisperBox(who)
end

-- The game's own link for a person, shown as `text`: a Battle.net friend's
-- (account name and id) or a character's. nil when there's no name.
function Pad.WhisperLink(who, text)
    if type(who) ~= "table" or type(who.name) ~= "string" or who.name == "" then return nil end
    if who.bn then
        if type(GetBNPlayerLink) ~= "function" then return nil end
        return GetBNPlayerLink(who.name, text, who.bn)
    end
    if type(GetPlayerLink) ~= "function" then return nil end
    return GetPlayerLink(who.name, text)
end

-- A mouse click on a Whisper control lands on the game's own player link, laid
-- unseen over the whole control on a frame made from the game's
-- InlineHyperlinkFrameTemplate. That template's click is the game's code, which
-- opens the game's chat box set to whisper that person, as a name clicked in
-- chat does. None of Daylight UI's code runs inside the click, so the box stays
-- clean (see above). On a controller the D-pad can't press a link: the overlay
-- hides and the control's own click runs Pad.Whisper. who = nil hides it too.
-- after(): runs once the game has handled the click (a menu closing).
local function fillOver(o, host)
    local w, h = host:GetWidth(), host:GetHeight()
    w = type(w) == "number" and math.max(1, math.floor(w)) or 1
    h = type(h) == "number" and math.max(1, math.floor(h)) or 1
    -- A link's click area is its text, so its text is a clear picture the size of the control.
    o.text:SetText(Pad.WhisperLink(o.who, "|TInterface\\Buttons\\WHITE8X8:" .. h .. ":" .. w .. "|t") or "")
end

function Pad.WhisperOver(host, who, after)
    if type(host) ~= "table" then return end
    local o = host.whisperOver
    if type(who) ~= "table" or Pad.On() or not Pad.WhisperLink(who, "") then
        if o then o.who = nil; o:Hide() end
        return
    end
    if not o then
        o = CreateFrame("Frame", nil, host, "InlineHyperlinkFrameTemplate")
        o:EnableMouse(false) -- the link takes the click; the wheel and the rest reach the control
        o:SetAlpha(0)        -- the control is what shows
        o:SetAllPoints(host)
        o:SetFrameLevel(host:GetFrameLevel() + 3)
        o.text = DUI.Style.Text(o, DUI.Style.SIZE.body, "CENTER")
        o.text:SetAllPoints(o)
        o.text.english = true -- a name and a clear picture, nothing to translate
        -- Hovering the link is hovering the control: its own light, no link tooltip.
        o:SetScript("OnHyperlinkEnter", function()
            local fn = host:GetScript("OnEnter")
            if fn then DUI.SafeCall(fn, host) end
        end)
        o:SetScript("OnHyperlinkLeave", function()
            local fn = host:GetScript("OnLeave")
            if fn then DUI.SafeCall(fn, host) end
        end)
        -- After the game's own click.
        o:HookScript("OnHyperlinkClick", function()
            DUI.Sound.Play("click")
            if type(o.after) == "function" then DUI.SafeCall(o.after) end
        end)
        host:HookScript("OnSizeChanged", function() if o.who then fillOver(o, host) end end)
        host.whisperOver = o
    end
    o.who, o.after = who, after
    fillOver(o, host)
    o:Show()
end

-- The channels a link can go to right now, in the game's own words.
local function channels()
    local keys, values = { "SAY" }, { SAY = SAY or L["Say"] }
    local function add(key, label, ok)
        if ok then keys[#keys + 1] = key; values[key] = label end
    end
    local home = type(LE_PARTY_CATEGORY_HOME) == "number" and LE_PARTY_CATEGORY_HOME or nil
    local inst = type(LE_PARTY_CATEGORY_INSTANCE) == "number" and LE_PARTY_CATEGORY_INSTANCE or nil
    add("INSTANCE_CHAT", INSTANCE_CHAT or L["Instance"], inst ~= nil and IsInGroup and IsInGroup(inst))
    add("RAID", RAID or L["Raid"], IsInRaid and IsInRaid(home))
    add("PARTY", PARTY or L["Party"], IsInGroup and IsInGroup(home) and not (IsInRaid and IsInRaid(home)))
    add("GUILD", GUILD or L["Guild"], IsInGuild and IsInGuild())
    return keys, values
end
Pad.Channels = channels

-- A link into the open chat box (or whatever the game's insert puts it in: the
-- macro text, the search it fills). Returns true when the click is dealt with:
-- something took the link, or the chat box is open in a chat lockdown and the
-- player was told why it stays out. Callers go on to the game's own click or
-- another action on false, and the game's click would write in the box too.
-- In a chat lockdown the game refuses the player's whole line once an addon has
-- written in it, whichever way it got there, so nothing is put in the box then.
-- The game's insert also gives the box the keyboard back (SetFocus). With the
-- controller UI on, going to another window takes it away, and getting it back
-- puts the chat on the controller's window list from inside this call: under
-- Daylight UI's taint, so sending or cancelling then had the game refuse
-- SetPreferredGamepadInteractTarget. A box that lost the keyboard just gets the
-- link; the player's own way back into it (the D-pad, a click, Enter) focuses it.
-- A chat box that held a secret whisper name answers a secret focus, which can't
-- be compared: counted as not focused, so it just gets the link.
local function focused(box)
    if type(box) ~= "table" or type(box.HasFocus) ~= "function" then return false end
    local f = box:HasFocus()
    return not DUI.IsSecret(f) and f == true
end

-- The boxes the game's insert serves before the chat (Mainline
-- ChatFrameUtilOverrides.lua), each only while it has the keyboard. The
-- profession search takes items alone; any other link goes on to the chat.
local function editorFocused(link)
    if focused(_G.MacroFrameText) then return true end
    local P = _G.ProfessionsFrame
    local search = type(P) == "table" and type(P.CraftingPage) == "table" and type(P.CraftingPage.RecipeList) == "table"
        and P.CraftingPage.RecipeList.SearchBox
    return focused(search) and string.find(link, "item:", 1, true) ~= nil
end
local function guildBoxFocused()
    local C = _G.CommunitiesFrame
    return type(C) == "table" and focused(C.ChatEditBox)
end

local function sayHeld()
    DUI.ShowError(L["Chat is locked here, so Daylight UI can't put this in the chat box."])
end

-- Daylight UI's own boxes that take a Shift-clicked link while you type in them
-- (the whisper card's reply, the whisper prompt). The game's insert only knows
-- its own chat box, so a link clicked while one of these has the keyboard went
-- nowhere. ok(box), when given, says whether the box takes links right now.
local linkBoxes = {}
local function linkBox()
    for box, ok in pairs(linkBoxes) do
        if focused(box) and box:IsVisible() and (ok == true or ok(box) == true) then return box end
    end
    return nil
end

local itemHooked
function DUI.LinkBox(box, ok)
    if type(box) ~= "table" or type(box.Insert) ~= "function" then return end
    linkBoxes[box] = type(ok) == "function" and ok or true
    -- The game's own item clicks (bags, gear, loot, its chat links) all end in
    -- HandleModifiedItemClick, whose insert finds no chat box to take the link.
    -- A post-hook on that global function: the game's click runs first and
    -- untouched. When the game's chat box was open it took the link and the
    -- keyboard, so no box of Daylight UI's is focused any more and nothing doubles.
    if not itemHooked and type(HandleModifiedItemClick) == "function" then
        itemHooked = true
        hooksecurefunc("HandleModifiedItemClick", function(link)
            if type(link) ~= "string" or DUI.IsSecret(link) then return end
            if not (type(IsModifiedClick) == "function" and IsModifiedClick("CHATLINK")) then return end
            local mine = linkBox()
            if mine then mine:Insert(link) end
        end)
    end
end

function DUI.InsertLink(link)
    if type(link) ~= "string" or link == "" then return false end
    local mine = linkBox()
    if mine then
        mine:Insert(link)
        return true
    end
    local U = type(ChatFrameUtil) == "table" and ChatFrameUtil or nil
    local box = U and type(U.GetActiveWindow) == "function" and U.GetActiveWindow()
    local open = type(box) == "table" and type(box.Insert) == "function"
    if not editorFocused(link) then
        local guild = guildBoxFocused()
        if (open or guild) and Pad.Lockdown() then
            sayHeld()
            return true
        end
        if open and not guild and not focused(box) then
            box:Insert(link)
            return true
        end
    end
    local insert = (U and U.InsertLink) or ChatEdit_InsertLink
    if type(insert) ~= "function" then return false end
    return insert(link) == true
end

-- Puts a link in the open chat box; with none open, a channel is picked from a
-- menu beside owner (at the mouse without one). In a chat lockdown no channel
-- takes it either, so the player is told instead of picking one for nothing.
function Pad.Share(link, owner)
    if type(link) ~= "string" or link == "" then return end
    if DUI.InsertLink(link) then return end
    if Pad.Lockdown() then return sayHeld() end
    local keys, values = channels()
    DUI.Widgets.OpenMenu(owner or UIParent, keys, values, nil, function(chatType)
        if Pad.Lockdown() then return sayHeld() end
        C_ChatInfo.SendChatMessage(link, chatType)
    end, nil, { atCursor = owner == nil })
end
