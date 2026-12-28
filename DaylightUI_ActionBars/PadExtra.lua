-- Extra controller buttons: L3 and R3 on every set, so eight more actions: two
-- with no trigger held, two with LT, two with RT, two with both.
--
-- L3 and R3 are bound to one secure button each (the router). A press reads
-- which triggers are down (GetGamePadState) and takes that set's action, so it
-- works in a fight. With no trigger held the sticks start as the game's own: out
-- of a fight, while no trigger is down, a stick whose no-trigger action was never
-- changed goes back to the game's binding (L3 autoruns, R3 opens the ping wheel).
-- Nothing can move a binding in a fight, and nothing secure sees a trigger before
-- the press, so a fight starts with both sticks on the routers: there R3 with no
-- trigger pings (/ping) and L3 does nothing, as autorun has no command an addon
-- may use. LB and RB stay the game's: holding them brings up its targeting, and
-- picking a party member with the D-pad, which an addon can't rebuild.
--
-- Each set shows its two over its crosses: L3 up beside the D-pad's, R3 up
-- beside the face buttons'. Actions are kept per character and talent set: a
-- spell, an item or a macro, put on from the bind prompt (Pad.BindAction: L3 or
-- R3, with the triggers for the set) or dropped on its picture with the mouse.

local _, ns = ...
local DUI = DaylightUI
local Pad = DUI.Pad
local L = DUI.L

local PadExtra = {}
ns.PadExtra = PadExtra

PadExtra.KEYS = { L3 = "PADLSTICK", R3 = "PADRSTICK" }
PadExtra.ORDER = { "L3", "R3" }
-- Each key's picture sits beside the up button of one of its set's crosses
-- (PadBars' copies, which grow and move with the set; buttons run left, up,
-- right, down): L3 left of the D-pad's up, R3 right of the face buttons' up,
-- top edges level and lifted a little, clear of the left and right buttons.
-- A set in one row (Button layout: Row) has them at its ends instead: L3 left of
-- the first button, R3 right of the last, level with the row.
PadExtra.OVER = { L3 = { i = 2, side = -1, row = 1 }, R3 = { i = 6, side = 1, row = 8 } }
PadExtra.SCALE = 0.6        -- of the button it sits beside
PadExtra.GAP, PadExtra.LIFT = 2, 3
-- The set the triggers bring up: none, LT, RT, both.
PadExtra.SET_OF = { [0] = "top", "left", "right", "bottom" }
PadExtra.SETS = { "top", "left", "right", "bottom" }
-- What a key does on the set with no trigger until something else is put
-- there: as close to the game's own as a macro gets.
PadExtra.DEFAULTS = {
    ["top.L3"] = { kind = "game", name = "Autorun (out of a fight)", icon = "Interface\\Icons\\Ability_Rogue_Sprint" },
    ["top.R3"] = { kind = "text", text = "/ping", name = "Ping", icon = "Interface\\Icons\\Ability_Hunter_MarkedForDeath" },
}
PadExtra.ROUTER = "DaylightUIPadExtra"      -- plus L3, R3
-- What the cursor holds for "Summon Random Favorite Mount", and its spell.
PadExtra.RANDOM_MOUNT, PadExtra.RANDOM_MOUNT_SPELL = 268435455, 150544
PadExtra.POLL = 0.02        -- seconds between two looks at the triggers
PadExtra.TINT_EVERY = 0.2   -- seconds between two looks at range and power
PadExtra.EMPTY = 0.35       -- an empty spot's alpha
-- A shoulder or stick the game treats as Shift, Ctrl or Alt never sends its own
-- press, so it is taken off that job while this is on and given back after.
PadExtra.EMULATE = { "GamePadEmulateShift", "GamePadEmulateCtrl", "GamePadEmulateAlt" }
PadExtra.STORE_V = 1

-- The router's press: which set the triggers pick, and that set's action.
PadExtra.ON_CLICK = [[
    local pad = GetGamePadState()
    local b = pad and pad.buttons
    local lt = b and b[self:GetAttribute("dui-lt") or 0] and true or false
    local rt = b and b[self:GetAttribute("dui-rt") or 0] and true or false
    local set = (lt and rt and "bottom") or (lt and "left") or (rt and "right") or "top"
    local kind = self:GetAttribute("dui-" .. set .. "-type")
    local value = self:GetAttribute("dui-" .. set .. "-value")
    local text = self:GetAttribute("dui-" .. set .. "-text")
    self:SetAttribute("type", kind)
    self:SetAttribute("spell", kind == "spell" and value or nil)
    self:SetAttribute("item", kind == "item" and value or nil)
    self:SetAttribute("toy", kind == "toy" and value or nil)
    self:SetAttribute("macro", kind == "macro" and value or nil)
    self:SetAttribute("macrotext", kind == "macro" and text or nil)
]]

local header, keys
local routers, rows = {}, {}

function PadExtra.Enabled() return DUI:Get("ActionBars", "padBars.extra") == true end
function PadExtra.On()
    local PadBars = ns.PadBars
    return PadExtra.Enabled() and Pad.On() and PadBars ~= nil and PadBars.On() == true
end
function PadExtra.Router(key) return routers[key] end
function PadExtra.Keys() return keys end
function PadExtra.Row(set) return rows[set] end

-- ---------------------------------------------------------------- the actions

-- This character's actions for the talent set in use: [set .. "." .. key] =
-- an action, or false where the player emptied it; pages 2 and 3 of the
-- controller bars (LB+RB) have their own, under set .. "." .. key .. "@" .. page.
local function store(make)
    local DB = DUI.DB
    local c = DB and DB.Character and DB.Character()
    if type(c) ~= "table" then return nil end
    if type(c.padExtra) ~= "table" or c.padExtra.v ~= PadExtra.STORE_V then
        if not make then return nil end
        c.padExtra = { v = PadExtra.STORE_V }
    end
    local group = DB.SpecGroup and DB.SpecGroup() or 1
    local t = c.padExtra[group]
    if type(t) ~= "table" then
        if not make then return nil end
        t = {}
        c.padExtra[group] = t
    end
    return t
end

local function valid(a)
    if type(a) ~= "table" then return nil end
    if (a.kind == "spell" or a.kind == "item" or a.kind == "toy") and type(a.id) == "number" then return a end
    if a.kind == "macro" and type(a.name) == "string" and a.name ~= "" then return a end
    if a.kind == "text" and type(a.text) == "string" and a.text ~= "" then return a end
    if a.kind == "game" and type(a.name) == "string" then return a end   -- a default only
    return nil
end

-- The controller bars' page up now (1 to 3).
function PadExtra.Page()
    local Pad = DUI.Pad
    return Pad and Pad.BarPage and Pad.BarPage() or 1
end

-- The page the routers and pictures were last set for. In a fight they stay on
-- it: nothing secure can see the page, so a page change waits for the fight's end.
local applied

local function slot(set, key, page)
    page = page or PadExtra.Page()
    return page > 1 and (set .. "." .. key .. "@" .. page) or (set .. "." .. key)
end
PadExtra.Slot = slot

-- What's on a set's key on a page (the page up now if not given).
function PadExtra.Get(set, key, page)
    local t = store(false)
    local a = t and t[slot(set, key, page)]
    if a == false then return nil end
    return valid(a) or PadExtra.DEFAULTS[set .. "." .. key]
end

-- What's on the mouse or controller cursor, as an action, or nil.
function PadExtra.FromCursor()
    local kind, a, b, c = GetCursorInfo()
    if kind == "spell" then
        -- "spell", its place in the spellbook, the book, its ID (or the ID alone).
        local id = type(c) == "number" and c or nil
        if not id and type(a) == "number" and b == nil then id = a end
        return id and { kind = "spell", id = id } or nil
    elseif kind == "item" and type(a) == "number" then
        -- A toy comes up as its item, but it's used from the toy box, not the bags.
        if type(PlayerHasToy) == "function" and PlayerHasToy(a) then return { kind = "toy", id = a } end
        return { kind = "item", id = a }
    elseif kind == "mount" and type(a) == "number" then
        -- A mount is summoned by casting its spell. "Summon Random Favorite Mount"
        -- comes up as its own id.
        if a == PadExtra.RANDOM_MOUNT then return { kind = "spell", id = PadExtra.RANDOM_MOUNT_SPELL } end
        local J = C_MountJournal
        local spell
        if type(J) == "table" and type(J.GetMountInfoByID) == "function" then spell = select(2, J.GetMountInfoByID(a)) end
        if type(spell) ~= "number" and type(J) == "table" and type(J.GetDisplayedMountInfo) == "function" then
            spell = select(2, J.GetDisplayedMountInfo(a))
        end
        return type(spell) == "number" and { kind = "spell", id = spell } or nil
    elseif kind == "battlepet" and type(a) == "string" then
        local name, icon
        local P = C_PetJournal
        if type(P) == "table" and type(P.GetPetInfoByPetID) == "function" then
            local _, custom, _, _, _, _, _, petName, petIcon = P.GetPetInfoByPetID(a)
            name, icon = custom or petName, petIcon
        end
        return { kind = "text", text = "/summonpet " .. a, name = name or a, icon = icon }
    elseif kind == "macro" and type(a) == "number" then
        local name = GetMacroInfo(a)
        return name and { kind = "macro", name = name } or nil
    end
    return nil
end

local applySoon

-- Puts an action on a set's key on a page (the page up now if not given); nil
-- leaves it empty.
function PadExtra.Put(set, key, action, page)
    if not PadExtra.KEYS[key] or not ns.PadBars.BARS[set] then return false end
    action = valid(action)
    local t = store(true)
    if not t then return false end
    local copy = false
    if action then
        copy = {}
        for k, v in pairs(action) do copy[k] = v end
    end
    t[slot(set, key, page)] = copy
    applySoon()
    return true
end

-- What's on the cursor onto a set's key; true if it took.
function PadExtra.PutCursor(set, key, page)
    local action = PadExtra.FromCursor()
    if not action then return false end
    return PadExtra.Put(set, key, action, page)
end

-- Every key of this talent set, on every page, back to how it starts.
function PadExtra.Reset()
    local t = store(false)
    if not t then return end
    for k in pairs(t) do t[k] = nil end
    applySoon()
end

-- A new rank learned (RankUp): every extra button of this character holding the
-- rank just below it, on every page and talent set, gets it, as the bars'
-- slots do. A lower rank kept on purpose (two below or more) stays.
function PadExtra.RankUp(newID)
    local RU = ns.RankUp
    local DB = DUI.DB
    local c = DB and DB.Character and DB.Character()
    if not RU or type(c) ~= "table" or type(c.padExtra) ~= "table" then return 0 end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(newID)
    local r = RU.RankOf(newID)
    if type(name) ~= "string" or not r or r < 2 then return 0 end
    local n = 0
    for group, t in pairs(c.padExtra) do
        if group ~= "v" and type(t) == "table" then
            for _, a in pairs(t) do
                if type(a) == "table" and a.kind == "spell" and type(a.id) == "number" and a.id ~= newID
                    and C_Spell.GetSpellName(a.id) == name and RU.RankOf(a.id) == r - 1 then
                    a.id = newID
                    n = n + 1
                end
            end
        end
    end
    if n > 0 then applySoon() end
    return n
end

-- The action's picture and count.
function PadExtra.Look(a)
    a = valid(a)
    if not a then return nil end
    if a.kind == "spell" then
        return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(a.id)
    elseif a.kind == "item" or a.kind == "toy" then
        local tex = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(a.id)
        local count = a.kind == "item" and C_Item and C_Item.GetItemCount and C_Item.GetItemCount(a.id) or nil
        return tex, count
    elseif a.kind == "macro" then
        local _, tex = GetMacroInfo(a.name)
        return tex
    end
    return a.icon
end

-- The spell an action casts, for its cooldown, range and power: the spell, or
-- the one a macro shows.
local function spellOf(a)
    if a.kind == "spell" then return a.id end
    if a.kind == "macro" and type(GetMacroSpell) == "function" then
        local id = GetMacroSpell(a.name)
        if type(id) == "number" then return id end
    end
    return nil
end
PadExtra.SpellOf = spellOf

local function plain(v) return type(v) == "number" and not DUI.IsSecret(v) end

-- The action's cooldown onto a sweep, as the bars set theirs (Buttons' sweep):
-- plain times go to SetCooldown, so a long one reads the same as on the bars.
-- In a fight the game hides a spell's times from addons; then the sweep gets
-- the game's duration object, which it runs by itself. An item's times are
-- never hidden.
function PadExtra.Sweep(cd, a)
    a = valid(a)
    local spell = a and spellOf(a)
    if spell then
        local info = C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(spell)
        if type(info) ~= "table" or info.isActive ~= true then cd:Clear(); return end
        if plain(info.startTime) and plain(info.duration) and (info.modRate == nil or plain(info.modRate)) then
            cd:SetCooldown(DUI.CooldownStart(info.startTime), info.duration, info.modRate)
        elseif C_Spell.GetSpellCooldownDuration then
            cd:SetCooldownFromDurationObject(C_Spell.GetSpellCooldownDuration(spell))
        else
            cd:Clear()
        end
        return
    end
    if a and (a.kind == "item" or a.kind == "toy") and C_Container and C_Container.GetItemCooldown then
        local start, duration, enable = C_Container.GetItemCooldown(a.id)
        if plain(start) and plain(duration) and duration > 0 and enable ~= 0 then
            cd:SetCooldown(DUI.CooldownStart(start), duration)
            return
        end
    end
    cd:Clear()
end

-- Whether the action can be used on the target now: out of range (true when
-- it is), and short of power or not usable at all. nil = can't tell (no
-- target, or the game won't say), shown as fine.
function PadExtra.State(a)
    a = valid(a)
    if not a then return nil, nil, nil end
    local spell = spellOf(a)
    local out, noPower, unusable
    local target = UnitExists and UnitExists("target")
    if spell then
        if target and C_Spell and C_Spell.IsSpellInRange then
            local r = C_Spell.IsSpellInRange(spell, "target")
            if r == false then out = true end
        end
        if C_Spell and C_Spell.IsSpellUsable then
            local usable, short = C_Spell.IsSpellUsable(spell)
            if short == true then noPower = true elseif usable == false then unusable = true end
        end
    elseif a.kind == "item" then
        if target and C_Item and C_Item.IsItemInRange then
            local r = C_Item.IsItemInRange(a.id, "target")
            if r == false then out = true end
        end
        if C_Item and C_Item.IsUsableItem then
            local usable, short = C_Item.IsUsableItem(a.id)
            if short == true then noPower = true elseif usable == false then unusable = true end
        end
    end
    return out, noPower, unusable
end

-- The type a secure button takes for the action, its value, and its macro text.
local function secure(a)
    if a.kind == "spell" then
        -- A mount isn't in the spellbook, and casting its spell by number does
        -- nothing: it's summoned by name, as a macro does it.
        local J = C_MountJournal
        if a.id == PadExtra.RANDOM_MOUNT_SPELL
            or (type(J) == "table" and type(J.GetMountFromSpell) == "function" and J.GetMountFromSpell(a.id)) then
            local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(a.id)
            if type(name) == "string" and name ~= "" then return "macro", nil, "/cast " .. name end
        end
        return "spell", a.id
    end
    if a.kind == "item" then return "item", "item:" .. a.id end
    if a.kind == "toy" then return "toy", a.id end
    if a.kind == "macro" then return "macro", a.name end
    if a.kind == "game" then return nil end      -- the game's own binding does it
    return "macro", nil, a.text
end

-- ---------------------------------------------------------------- the routers

local function padIndex(name)
    local G = C_GamePad
    if type(G) ~= "table" or type(G.ButtonBindingToIndex) ~= "function" then return 0 end
    local i = G.ButtonBindingToIndex(name)
    return type(i) == "number" and i >= 0 and i + 1 or 0
end

local sync, apply     -- below
local glyphsHeld    -- the held set the stick pictures were last painted for

local followAll, tintAll     -- below

-- The one check for all eight, while this is on (keys is hidden when off, so it
-- stops): the triggers, the page, the held set, the pictures' sizes, and every
-- PadExtra.TINT_EVERY range and power.
local waited, tinted = 0, 0
local function tick(_, dt)
    dt = dt or 0
    waited, tinted = waited + dt, tinted + dt
    if waited < PadExtra.POLL then return end
    waited = 0
    if not PadExtra.On() then return end
    -- LB+RB turned the page: the routers and pictures follow, out of a fight.
    if applied and not InCombatLockdown() and PadExtra.Page() ~= applied then
        DUI.SafeCall(apply)
    end
    -- A set came up or went down: "while held" prompts follow it.
    if ns.PadBars.Held and ns.PadBars.Held() ~= glyphsHeld then
        DUI.SafeCall(PadExtra.PaintGlyphs)
    end
    DUI.SafeCall(followAll)
    if tinted >= PadExtra.TINT_EVERY then
        tinted = 0
        DUI.SafeCall(tintAll)
    end
    -- A trigger pressed or let go moves the sticks between the game and the routers.
    DUI.SafeCall(sync)
end
PadExtra.Tick = tick

local function build()
    if header then return end
    header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    keys = CreateFrame("Frame", nil, UIParent)
    keys:Hide()
    keys:SetScript("OnUpdate", tick)
    for key in pairs(PadExtra.KEYS) do
        local r = CreateFrame("Button", PadExtra.ROUTER .. key, UIParent, "SecureActionButtonTemplate")
        r:RegisterForClicks("AnyDown", "AnyUp")
        r:SetAttribute("useOnKeyDown", true)
        SecureHandlerWrapScript(r, "OnClick", header, PadExtra.ON_CLICK)
        routers[key] = r
    end
end

-- Every set's action onto the routers. Out of a fight only.
apply = function()
    if not header then return end
    if InCombatLockdown() then return DUI.AfterCombat(apply, "padextra:apply") end
    local on = PadExtra.On()
    applied = PadExtra.Page()
    local lt, rt = padIndex(Pad.TriggerKey("LT")), padIndex(Pad.TriggerKey("RT"))
    for key, r in pairs(routers) do
        r:SetAttribute("dui-lt", lt)
        r:SetAttribute("dui-rt", rt)
        for _, set in ipairs(PadExtra.SETS) do
            local a = on and PadExtra.Get(set, key, applied) or nil
            local kind, value, text
            if a then kind, value, text = secure(a) end
            r:SetAttribute("dui-" .. set .. "-type", kind)
            r:SetAttribute("dui-" .. set .. "-value", value)
            r:SetAttribute("dui-" .. set .. "-text", text)
        end
    end
    PadExtra.Paint()
end
applySoon = DUI.Soon(function() DUI.SafeCall(apply) end)
PadExtra.Apply = apply

-- A key the game emulates a modifier with never sends its own press, so while
-- this is on it is taken off that job. The game's settings are the account's,
-- so what they were is kept account-wide (DaylightUIDB.padExtraEmulate), and
-- given back when this goes off and at every logout or reload: the game never
-- keeps them changed for another character, or with Daylight UI switched off.
-- The next login takes them again while this is on.
local function emulateStore(make)
    local DB = DUI.DB
    local root = DB and DB.Root and DB.Root()
    if type(root) ~= "table" then return nil end
    if type(root.padExtraEmulate) ~= "table" then
        if not make then return nil end
        root.padExtraEmulate = {}
    end
    return root.padExtraEmulate, root
end

local function emulate(on)
    if type(GetCVar) ~= "function" or type(SetCVar) ~= "function" then return end
    if on then
        local saved, root = emulateStore(true)
        if not saved then return end
        for _, cvar in ipairs(PadExtra.EMULATE) do
            local v = GetCVar(cvar)
            for _, pad in pairs(PadExtra.KEYS) do
                if v == pad then
                    saved[cvar] = v
                    SetCVar(cvar, "none")
                end
            end
        end
        if not next(saved) then root.padExtraEmulate = nil end
    else
        local saved, root = emulateStore(false)
        if not saved then return end
        for cvar, v in pairs(saved) do
            if GetCVar(cvar) == "none" then SetCVar(cvar, v) end
        end
        root.padExtraEmulate = nil
    end
end
PadExtra.GiveBack = function() emulate(false) end

-- On or off, from the setting, the controller mode and Daylight UI's bars.
-- Which keys are on the routers ("router") and which are left to the game's own
-- binding ("game").
local bound = {}

-- The game's own binding does a stick's press: out of a fight, with no trigger
-- held, while its no-trigger action was never changed.
local function gameOwns(key)
    local t = store(false)
    if t and t[slot("top", key, applied)] ~= nil then return false end
    return ns.PadBars.Read() == "top"
end

-- The game's own uses of a stick press: in a window of the game's that has the
-- D-pad (R3 sets how many to make in Professions, resets the character on
-- Inspect), on its menu wheel (R3 cancels a pick) and with LB held (L3 and R3
-- center and flip the camera). Daylight UI's own windows have none. While one is
-- up, out of a fight, both sticks are the game's whatever is put on them.
function PadExtra.GameUses()
    local Pad = DUI.Pad
    local m = type(GamepadMode) == "table" and GamepadMode.FrameControlsManager or nil
    if type(m) == "table" and m.isUIFocused == true and type(m.GetActiveFrame) == "function" then
        local f = m:GetActiveFrame()
        if f ~= nil and not (Pad and Pad.Followed and Pad.Followed(f)) then return true end
    end
    local wheel = _G.GamepadRadial
    if type(wheel) == "table" and type(wheel.IsShown) == "function" and wheel:IsShown() then return true end
    if Pad and Pad.ReadState and Pad.Down then
        Pad.ReadState()
        if Pad.Down("PADLSHOULDER") then return true end
    end
    return false
end

-- Each stick on its router or the game's binding. fight: a fight is starting
-- (the last moment a binding may move), so both go to the routers.
sync = function(force, fight)
    if not keys or not PadExtra.On() then return end
    -- Out of a fight the sticks wait while the bind prompt or another piece holds
    -- them (Pad.sticks[name] = true, like the window swap's R3).
    if not fight and (InCombatLockdown() or (DUI.Pad and (DUI.Pad.prompt or next(DUI.Pad.sticks or {})))) then return end
    local uses = not fight and PadExtra.GameUses()
    for key, pad in pairs(PadExtra.KEYS) do
        local want = (not fight and (uses or gameOwns(key))) and "game" or "router"
        if force or bound[key] ~= want then
            if want == "game" then
                SetOverrideBinding(keys, true, pad, nil)
            else
                SetOverrideBindingClick(keys, true, pad, routers[key]:GetName())
            end
            bound[key] = want
        end
    end
end
PadExtra.Sync = sync
PadExtra.Bound = function(key) return bound[key] end

local function refresh()
    if InCombatLockdown() then return DUI.AfterCombat(refresh, "padextra:refresh") end
    local on = PadExtra.On()
    if not on and not header then
        emulate(false)
        return
    end
    build()
    ClearOverrideBindings(keys)
    bound = {}
    keys:SetShown(on)
    if on then
        emulate(true)
        sync(true)
    else
        emulate(false)
    end
    apply()
end
PadExtra.Refresh = refresh
local refreshSoon = DUI.Soon(function() DUI.SafeCall(refresh) end)

-- ---------------------------------------------------------------- the pictures

local function drawTip(f)
    local a = PadExtra.Get(f.set, f.key, applied)
    if not GameTooltip then return end
    GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
    if a and a.kind == "spell" and GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(a.id)
    elseif a and (a.kind == "item" or a.kind == "toy") and GameTooltip.SetItemByID then
        GameTooltip:SetItemByID(a.id)
    else
        GameTooltip:SetText(a and ((a.kind == "text" or a.kind == "game") and L[a.name] or a.name) or L["Extra button"])
        if not a then
            local ink = DUI.Style.INK.TEXT
            GameTooltip:AddLine(L["Bind a spell or item here from its menu, or drop one on it."], ink[1], ink[2], ink[3], true)
        end
    end
    GameTooltip:Show()
end

local function drop(f)
    if InCombatLockdown() or not GetCursorInfo() then return end
    if PadExtra.PutCursor(f.set, f.key) then
        ClearCursor()
        if DUI.Sound then DUI.Sound.Play("snap") end
    end
end

local function makeSpot(parent, set, key)
    local Style = DUI.Style
    local f = CreateFrame("Button", nil, parent)
    f.set, f.key = set, key
    Style.Shell(f, { borderPx = 1, noBevel = true })
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    f.icon:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    Style.CropIcon(f.icon)
    f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    f.cd:SetAllPoints(f.icon)
    if f.cd.SetHideCountdownNumbers then f.cd:SetHideCountdownNumbers(true) end
    f.count = Style.Text(f, Style.SIZE.small, "RIGHT")
    f.count:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    -- The stick's picture, drawn and set like the bars' button prompts.
    f.glyph = Style.Text(f, 14, "CENTER")
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local Parts = DUI.Win and DUI.Win.Parts
    f:SetScript("OnEnter", Parts and Parts.ItemTip(drawTip) or drawTip)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f:SetScript("OnReceiveDrag", drop)
    f:SetScript("OnClick", function(self, button)
        if InCombatLockdown() then return end
        if button == "RightButton" then
            PadExtra.Put(self.set, self.key, nil)
        else
            drop(self)
        end
    end)
    return f
end

-- Keeps a picture over its button: the size follows the button's as the set
-- grows and shrinks.
local function follow(f)
    local b = f.over
    local w = b and b:GetWidth()
    if type(w) ~= "number" or w == f.width then return end
    f.width = w
    local size = w * PadExtra.SCALE
    f:SetSize(size, size)
    f:ClearAllPoints()
    if f.inRow then
        if f.side < 0 then
            f:SetPoint("RIGHT", b, "LEFT", -PadExtra.GAP, 0)
        else
            f:SetPoint("LEFT", b, "RIGHT", PadExtra.GAP, 0)
        end
    elseif f.side < 0 then
        f:SetPoint("TOPRIGHT", b, "TOPLEFT", -PadExtra.GAP, PadExtra.LIFT)
    else
        f:SetPoint("TOPLEFT", b, "TOPRIGHT", PadExtra.GAP, PadExtra.LIFT)
    end
end

local function buildRows()
    for _, set in ipairs(PadExtra.SETS) do
        local frame = ns.PadBars.Set(set)
        if frame and not rows[set] then
            local row = { spots = {} }
            for n, key in ipairs(PadExtra.ORDER) do
                local f = makeSpot(frame, set, key)
                f.side = PadExtra.OVER[key].side
                row.spots[n] = f
            end
            function row:SetShown(on) for _, f in ipairs(self.spots) do f:SetShown(on) end end
            function row:IsShown() return self.spots[1]:IsShown() end
            rows[set] = row
        end
        local row = rows[set]
        if row then
            for _, f in ipairs(row.spots) do
                local over = PadExtra.OVER[f.key]
                local inRow = ns.PadBars.Opt(set, "shape") == "row"
                local b = ns.PadBars.Copy(set, inRow and over.row or over.i)
                if b ~= f.over or inRow ~= f.inRow then f.over, f.inRow, f.width = b, inRow, nil end
                if b then f:SetFrameLevel(b:GetFrameLevel() + 1) end
                follow(f)
            end
        end
    end
end

-- Every picture's size and spot, from the one check (tick).
followAll = function()
    for _, row in pairs(rows) do
        for _, f in ipairs(row.spots) do follow(f) end
    end
end

-- Out of range, short of power or not usable: tinted as the bars' buttons are
-- (Skin's colors; the controller look's range by color or by fading).
local function tint(f, a)
    local Skin = ns.Skin
    local out, noPower, unusable = PadExtra.State(a)
    local L = Skin and Skin.LookFor and Skin.LookFor("pad")
    local byColor = type(L) == "table" and L.range == "color"
    local col, alpha
    if byColor then
        col = out and (L.rangeColor or Skin.RANGE_COLOR) or noPower and Skin.NO_POWER_COLOR or unusable and Skin.UNUSABLE or nil
        alpha = 1
    else
        alpha = (out or noPower) and Skin.OUT_OF_RANGE or 1
        col = (unusable and not (out or noPower)) and Skin.UNUSABLE or nil
    end
    f.out, f.noPower, f.unusable = out, noPower, unusable
    if col then f.icon:SetVertexColor(col[1], col[2], col[3]) else f.icon:SetVertexColor(1, 1, 1) end
    f.icon:SetAlpha(alpha)
end

tintAll = function()
    for _, row in pairs(rows) do
        for _, f in ipairs(row.spots) do
            local a = PadExtra.Get(f.set, f.key, applied)
            if a then tint(f, a) end
        end
    end
end
PadExtra.TintAll = function() tintAll() end

-- The stick's picture follows its set's Button prompts settings, as the bars'
-- buttons do: shown while held, always or never; its size; its corner.
local function paintGlyph(f, held)
    local PadBars = ns.PadBars
    local set = f.set
    local mode = PadBars.Opt(set, "glyphs")
    local text
    if mode == "all" or (mode == "held" and set == held) then
        local Keys = ns.Keys
        text = Keys and Keys.PadGlyph and Keys.PadGlyph(PadExtra.KEYS[f.key]) or nil
        if type(text) ~= "string" or not string.find(text, "^|A:") then text = nil end
    end
    f.glyph:SetShown(text ~= nil)
    if not text then return end
    local corner = PadBars.Opt(set, "glyphCorner")
    if not PadBars.CORNERS[corner] then corner = "BOTTOMRIGHT" end
    if f.corner ~= corner then
        f.corner = corner
        local right, bottom = string.find(corner, "RIGHT") ~= nil, string.find(corner, "BOTTOM") ~= nil
        f.glyph:ClearAllPoints()
        f.glyph:SetPoint("CENTER", f, corner, PadBars.GLYPH.x * (right and 1 or -1), PadBars.GLYPH.y * (bottom and 1 or -1))
    end
    DUI.Style.SetTextSize(f.glyph, PadBars.Opt(set, "glyphSize"))
    f.glyph:SetText(text)
end

function PadExtra.PaintGlyphs()
    local held = ns.PadBars.Held and ns.PadBars.Held() or nil
    glyphsHeld = held
    for _, row in pairs(rows) do
        for _, f in ipairs(row.spots) do paintGlyph(f, held) end
    end
end

-- Each picture from its action: icon, count, cooldown; an empty spot is faint.
function PadExtra.Paint()
    local on = PadExtra.On()
    if on then buildRows() end
    for _, row in pairs(rows) do
        row:SetShown(on)
        if on then
            for _, f in ipairs(row.spots) do
                local a = PadExtra.Get(f.set, f.key, applied)
                local tex, count = PadExtra.Look(a)
                f.icon:SetTexture(tex)
                f.icon:SetShown(tex ~= nil)
                f:SetAlpha(a and 1 or PadExtra.EMPTY)
                f.count:SetText((type(count) == "number" and not DUI.IsSecret(count) and count > 1) and count or "")
                DUI.SafeCall(PadExtra.Sweep, f.cd, a)
                if a then tint(f, a) end
            end
        end
    end
    if on then PadExtra.PaintGlyphs() end
end
local paintSoon = DUI.Soon(function() DUI.SafeCall(PadExtra.Paint) end)

-- ---------------------------------------------------------------- the bind prompt

-- Pad.BindAction's prompt: L3 / R3 put the action on the set the triggers pick.
Pad.Extra = {
    On = function() return PadExtra.On() end,
    Has = function(set, key) return PadExtra.KEYS[key] ~= nil and ns.PadBars.BARS[set] ~= nil end,
    Put = function(set, key, page) return PadExtra.PutCursor(set, key, page) end,
    -- Emptied from the prompt's clear mode: really empty, not the game's own.
    Clear = function(set, key, page) return PadExtra.Put(set, key, nil, page) end,
    Rebind = function() refresh() end,
    -- The picture of what's on a set's key, or nil.
    Look = function(set, key, page)
        local a = PadExtra.Get(set, key, page)
        return a and (PadExtra.Look(a)) or nil
    end,
}

-- ---------------------------------------------------------------- wiring

DUI.On("PadChanged", refreshSoon)
DUI.On("Login", refreshSoon)
DUI.On("SettingChanged", function(scope, path)
    if scope ~= "ActionBars" or type(path) ~= "string" then return end
    if path == "padBars.extra" or path == "padBars.enabled" or string.find(path, "^padBars%.sets%.") then refreshSoon() end
end)
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "GAME_PAD_CONFIGS_CHANGED", "GAME_PAD_CONNECTED" }) do
    DUI.RegisterEvent(event, refreshSoon)
end
-- The game's Shift, Ctrl and Alt settings go back at every logout and reload
-- (the next login takes them again while this is on).
DUI.RegisterEvent("PLAYER_LOGOUT", function() DUI.SafeCall(emulate, false) end)
-- A fight starts: the sticks go to the routers while that is still allowed.
DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function() DUI.SafeCall(sync, false, true) end)
DUI.RegisterEvent("PLAYER_REGEN_ENABLED", function() DUI.SafeCall(sync) end)
-- Moving our own override bindings fires UPDATE_BINDINGS too: only the routers'
-- trigger buttons are read again then, not the bindings.
for _, event in ipairs({ "ACTIVE_TALENT_GROUP_CHANGED", "UPDATE_MACROS", "UPDATE_BINDINGS" }) do
    DUI.RegisterEvent(event, applySoon)
end
for _, event in ipairs({ "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED", "SPELLS_CHANGED" }) do
    DUI.RegisterEvent(event, function() if PadExtra.On() then paintSoon() end end)
end
for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "SPELL_UPDATE_USABLE" }) do
    DUI.RegisterEvent(event, function() if PadExtra.On() then DUI.SafeCall(tintAll) end end)
end
