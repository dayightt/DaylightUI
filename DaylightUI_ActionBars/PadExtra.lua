-- Extra controller buttons: L3 and R3 on every set, so eight more actions: two
-- with no trigger held, two with LT, two with RT, two with both; and LB and RB
-- on the three sets a trigger brings up, six more (with no trigger they are the
-- game's targeting and paging).
--
-- L3 and R3 are bound to one secure button each (the router). A press reads
-- which triggers are down (GetGamePadState) and takes that set's action, so it
-- works in a fight. The set with no trigger starts with the game's autorun on
-- L3 and its ping wheel on R3 (PadExtra.DEFAULTS): while one is there the stick
-- is left to the game's own binding.
--
-- To know that before a press in a fight too, the triggers are taken (see "the
-- triggers" below): a secure button on each sees it go down and up, moves the
-- sticks between the routers and the game, and does the game's own work of
-- switching the D-pad and face buttons to the set held up. LB and RB with no
-- trigger stay the game's: holding them brings up its targeting, and picking a
-- party member with the D-pad, which an addon can't rebuild.
--
-- Each set shows its own beside its crosses: LB up beside the D-pad's, RB up
-- beside the face buttons', L3 and R3 down beside them. An LB or RB with nothing
-- put on it stays the game's, and LB with LT or RB with RT is left to the game's
-- class button while the player's class has one there (PadExtra.CLASS). Actions
-- are kept per character and talent set: a spell, an item or a macro, put on
-- from the bind prompt (Pad.BindAction: the extra button, with the triggers for
-- the set) or dropped on its picture with the mouse.

local _, ns = ...
local DUI = DaylightUI
local Pad = DUI.Pad
local L = DUI.L

local PadExtra = {}
ns.PadExtra = PadExtra

PadExtra.KEYS = { L3 = "PADLSTICK", R3 = "PADRSTICK", LB = "PADLSHOULDER", RB = "PADRSHOULDER" }
PadExtra.ORDER = { "L3", "R3", "LB", "RB" }
-- The sticks; the shoulders are extras only with a trigger held.
PadExtra.STICKS = { L3 = "PADLSTICK", R3 = "PADRSTICK" }
-- The game's class buttons (paladin auras, druid forms, warrior stances, hunter
-- and warlock pets): LB + LT brings up the left one, RB + RT the right one,
-- whatever else is held, so with both triggers too. While the player's class
-- has one, those shoulders are left to it: the game presses it from its own
-- code (not a click a secure wrap could hold back).
PadExtra.CLASS = { ["left.LB"] = "LeftClassAction", ["bottom.LB"] = "LeftClassAction",
                   ["right.RB"] = "RightClassAction", ["bottom.RB"] = "RightClassAction" }
function PadExtra.ClassButton(set, key)
    local name = PadExtra.CLASS[set .. "." .. key]
    local f = _G.GamepadMainActionBarFrame
    local b = name and type(f) == "table" and type(f.PageUnit) == "table" and f.PageUnit[name] or nil
    return type(b) == "table" and type(b.IsShown) == "function" and b:IsShown() == true
end
-- The game's class buttons switched off (Game's class buttons, with the extras on):
-- Daylight UI hides them out of a fight, so they can't open with their shoulder.
function PadExtra.ClassOff()
    return PadExtra.On() and DUI:Get("ActionBars", "padBars.classButtons") == false
end
local classHidden = {}
function PadExtra.ClassSync()
    if InCombatLockdown() then return end
    local f = _G.GamepadMainActionBarFrame
    local unit = type(f) == "table" and f.PageUnit or nil
    if type(unit) ~= "table" then return end
    local off, changed = PadExtra.ClassOff(), false
    for _, name in ipairs({ "LeftClassAction", "RightClassAction" }) do
        local b = unit[name]
        if type(b) == "table" and type(b.IsShown) == "function" then
            if off and b:IsShown() then
                b:Hide()
                classHidden[name], changed = true, true
            elseif not off and classHidden[name] then
                classHidden[name], changed = nil, true
                b:Show()
            end
        end
    end
    if changed and PadExtra.Apply then DUI.SafeCall(PadExtra.Apply) end
end

function PadExtra.Has(set, key)
    if not PadExtra.KEYS[key] or not (ns.PadBars and ns.PadBars.BARS[set]) then return false end
    if PadExtra.STICKS[key] then return true end
    return set ~= "top" and not PadExtra.ClassButton(set, key)
end
-- Each key's picture sits beside a button of one of its set's crosses (PadBars'
-- copies, which grow and move with the set; buttons run left, up, right, down):
-- LB left of the D-pad's up, RB right of the face buttons' up, top edges level
-- and lifted a little; L3 left of the D-pad's down, R3 right of the face
-- buttons' down, bottom edges level and lowered as much. A set in one row
-- (Button layout: Row) has them at its ends instead: L3 left of the first
-- button and LB left of L3, R3 right of the last and RB right of R3.
PadExtra.OVER = { LB = { i = 2, side = -1, row = 1, next = "L3" }, RB = { i = 6, side = 1, row = 8, next = "R3" },
                  L3 = { i = 4, side = -1, row = 1, low = true }, R3 = { i = 8, side = 1, row = 8, low = true } }
PadExtra.SCALE = 0.6        -- of the button it sits beside
PadExtra.GAP, PadExtra.LIFT = 2, 3
-- The set the triggers bring up: none, LT, RT, both.
PadExtra.SET_OF = { [0] = "top", "left", "right", "bottom" }
PadExtra.SETS = { "top", "left", "right", "bottom" }
-- The set with no trigger keeps the game's own L3 and R3 until something else is
-- put there: autorun and the ping wheel (its own binding does them). The other
-- sets' sticks start empty.
PadExtra.AUTORUN = { kind = "game", name = "Autorun", icon = "Interface\\Icons\\Ability_Rogue_Sprint" }
PadExtra.PING = { kind = "game", name = "Ping", icon = "Interface\\Icons\\Ability_Hunter_MarkedForDeath" }
PadExtra.DEFAULTS = { ["top.L3"] = PadExtra.AUTORUN, ["top.R3"] = PadExtra.PING }
-- The game's own commands an extra button can take (Put autorun / Put ping in
-- the options): the key is bound straight to the game's binding.
PadExtra.COMMANDS = {
    TOGGLEAUTORUN = { name = "Autorun", icon = PadExtra.AUTORUN.icon },
    TOGGLEPINGSYSTEM = { name = "Ping", icon = PadExtra.PING.icon },
}
function PadExtra.Command(command)
    local c = PadExtra.COMMANDS[command]
    return c and { kind = "bind", command = command, name = c.name, icon = c.icon } or nil
end
-- The bind prompt for one of them: press the extra button to put it on.
function PadExtra.BindCommand(command)
    local a = PadExtra.Command(command)
    local Pad = DUI.Pad
    if not (a and Pad and Pad.BindAction) then return false end
    return Pad.BindAction({ action = a, icon = a.icon, name = L[a.name] })
end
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

-- The game sends the sticks' tilts as keys (PADRSTICKUP...) only with this on.
-- A wheel needs them: a tilt let go, back in the middle, uses the place last
-- pointed at, as the game's own wheels do, and only a key can do that in a fight.
PadExtra.AXIS_CVAR = "GamePadStickAxisButtons"
PadExtra.WHEEL_DIRS = { "UP", "RIGHT", "DOWN", "LEFT" }
PadExtra.WHEEL_DIR_BUTTON = "DaylightUIPadWheelDir"

-- Snippet pieces: the place the right stick points at (i, or nil in the middle)
-- and a place's action onto self.
local PICK = [[
        local i
        local st = pad and pad.sticks and pad.sticks[owner:GetAttribute("rstick") or 2]
        local x, y = st and st.x or 0, st and st.y or 0
        if x * x + y * y >= (owner:GetAttribute("dead") or 0.25) then
            local a = math.atan2(x, y)
            if a < 0 then a = a + 2 * math.pi end
            i = math.floor(a / (math.pi / 4) + 0.5) % 8 + 1
        end
]]
local USE = [[
        local pre = i and ("wheel-" .. open .. "-" .. i) or nil
        local kind = pre and owner:GetAttribute(pre .. "-type") or nil
        local value = pre and owner:GetAttribute(pre .. "-value") or nil
        local text = pre and owner:GetAttribute(pre .. "-text") or nil
        self:SetAttribute("type", kind)
        self:SetAttribute("spell", kind == "spell" and value or nil)
        self:SetAttribute("item", kind == "item" and value or nil)
        self:SetAttribute("toy", kind == "toy" and value or nil)
        self:SetAttribute("macro", kind == "macro" and value or nil)
        self:SetAttribute("macrotext", kind == "macro" and text or nil)
]]

-- The header's: a wheel put away (used, or pressed again).
PadExtra.WHEEL_CLOSE = [[
    local key = self:GetAttribute("wkey")
    self:SetAttribute("wopen", nil)
    self:SetAttribute("wkey", nil)
    self:SetAttribute("wpick", nil)
    self:SetAttribute("wheld-UP", nil)
    self:SetAttribute("wheld-RIGHT", nil)
    self:SetAttribute("wheld-DOWN", nil)
    self:SetAttribute("wheld-LEFT", nil)
    self:ClearBindings()
    local w = self:GetFrameRef("wheel")
    if w then w:Hide() end
    local trig = self:GetFrameRef("trig")
    if trig then trig:SetAttribute("state-wheel", "") end
    local r = key and self:GetFrameRef("router-" .. key)
    if r then r:SetAttribute("dui-open", nil) end
]]

-- A right stick tilt while a wheel is up: the place it points at is kept; once
-- every tilt is let go (the stick back in the middle) that place is used.
PadExtra.WHEEL_DIR_CLICK = [[
    self:SetAttribute("type", nil)
    local open = owner:GetAttribute("wopen")
    if not open then return end
    local pad = GetGamePadState()
]] .. PICK .. [[
    if i then owner:SetAttribute("wpick", i) end
    local dir = self:GetAttribute("dui-dir")
    owner:SetAttribute("wheld-" .. dir, down and true or nil)
    if down then return end
    if owner:GetAttribute("wheld-UP") or owner:GetAttribute("wheld-RIGHT")
        or owner:GetAttribute("wheld-DOWN") or owner:GetAttribute("wheld-LEFT") then return end
    i = owner:GetAttribute("wpick")
    if not i then return end
]] .. USE .. [[
    owner:RunAttribute("_wclose")
]]

-- The router's press: which set the triggers pick, and that set's action.
PadExtra.ON_CLICK = [[
    local pad = GetGamePadState()
    -- A wheel up: an extra button pressed puts it away, and does nothing else.
    if down and owner:GetAttribute("wopen") then
        owner:RunAttribute("_wclose")
        self:SetAttribute("type", nil)
        self:SetAttribute("dui-swallow", true)
        return
    end
    if not down and self:GetAttribute("dui-swallow") then
        self:SetAttribute("dui-swallow", nil)
        self:SetAttribute("type", nil)
        return
    end
    local open = self:GetAttribute("dui-open")
    if open and not down then
        -- The wheel's button let go: the place the right stick points at, or,
        -- with the stick in the middle, the wheel stays up (a tilt let go uses it).
        self:SetAttribute("dui-open", nil)
        self:SetAttribute("type", nil)
]] .. PICK .. [[
        if not i then return end
]] .. USE .. [[
        owner:RunAttribute("_wclose")
        return
    end
    local b = pad and pad.buttons
    local lt = b and b[self:GetAttribute("dui-lt") or 0] and true or false
    local rt = b and b[self:GetAttribute("dui-rt") or 0] and true or false
    local set = (lt and rt and "bottom") or (lt and "left") or (rt and "right") or "top"
    local kind = self:GetAttribute("dui-" .. set .. "-type")
    local value = self:GetAttribute("dui-" .. set .. "-value")
    local text = self:GetAttribute("dui-" .. set .. "-text")
    if kind == "wheel" then
        if not down then return end
        -- A wheel up: until a place is used or the button is pressed again.
        self:SetAttribute("dui-open", value)
        owner:SetAttribute("wopen", value)
        owner:SetAttribute("wkey", self:GetAttribute("dui-key"))
        owner:SetAttribute("wpick", nil)
        owner:SetBindingClick(true, "PADRSTICKUP", "DaylightUIPadWheelDirUP")
        owner:SetBindingClick(true, "PADRSTICKRIGHT", "DaylightUIPadWheelDirRIGHT")
        owner:SetBindingClick(true, "PADRSTICKDOWN", "DaylightUIPadWheelDirDOWN")
        owner:SetBindingClick(true, "PADRSTICKLEFT", "DaylightUIPadWheelDirLEFT")
        self:SetAttribute("useOnKeyDown", false)
        self:SetAttribute("type", nil)
        local w = owner:GetFrameRef("wheel")
        if w then
            local key = self:GetAttribute("dui-key")
            local x, y = owner:GetAttribute("wx-" .. set .. "-" .. key), owner:GetAttribute("wy-" .. set .. "-" .. key)
            if x and y then
                w:ClearAllPoints()
                w:SetPoint("CENTER", "$screen", "BOTTOMLEFT", x, y)
            end
            w:SetAttribute("wheel", value)
            w:Show()
        end
        -- The triggers may be let go first: the button stays this router's.
        local trig = owner:GetFrameRef("trig")
        if trig then trig:SetAttribute("state-wheel", self:GetAttribute("dui-key")) end
        return
    end
    if down then self:SetAttribute("useOnKeyDown", true) end
    self:SetAttribute("type", kind)
    self:SetAttribute("spell", kind == "spell" and value or nil)
    self:SetAttribute("item", kind == "item" and value or nil)
    self:SetAttribute("toy", kind == "toy" and value or nil)
    self:SetAttribute("macro", kind == "macro" and value or nil)
    self:SetAttribute("macrotext", kind == "macro" and text or nil)
]]

local header, keys
local routers, rows = {}, {}
local trig, trigKeys     -- the triggers' secure header and the frame owning their keys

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
    if a.kind == "bind" and PadExtra.COMMANDS[a.command] then return a end
    if a.kind == "wheel" and PadExtra.Wheel(a.id) then return a end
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
    if not PadExtra.Has(set, key) then return false end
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

-- ---------------------------------------------------------------- the wheels

-- Wheels of the player's own: eight places each, opened by holding the extra
-- button the wheel is put on; the right stick points at a place and letting go
-- of the button uses it (with the stick in the middle, nothing). Per character
-- and talent set: { list = { { id =, slots = { [1-8] = action } } }, next = id }.
-- Places go round from the top, clockwise.
PadExtra.WHEEL_SLOTS = 8
PadExtra.WHEEL_ICON = "Interface\\Icons\\INV_Misc_Gear_01"
PadExtra.WHEEL_DEAD = 0.5     -- how far the stick must point to pick a place (0-1)
-- The game's own spell wheels' layout (FlyoutRadial.lua): places 60 px out,
-- their icons 36 px.
PadExtra.WHEEL_RADIUS = 60
PadExtra.WHEEL_CELL = 40
PadExtra.WHEEL_EMPTY = 0.35   -- an empty place's alpha without PadWheel (padHud.wheelEmpty)
-- Pictures a wheel can show instead of its first place's (Wheels page).
PadExtra.WHEEL_ICONS = {
    { key = "gear", icon = "Interface\\Icons\\INV_Misc_Gear_01", name = "Gear" },
    { key = "book", icon = "Interface\\Icons\\INV_Misc_Book_09", name = "Book" },
    { key = "orb", icon = "Interface\\Icons\\INV_Misc_Orb_01", name = "Orb" },
    { key = "shield", icon = "Interface\\Icons\\INV_Shield_06", name = "Shield" },
    { key = "sword", icon = "Interface\\Icons\\INV_Sword_04", name = "Sword" },
    { key = "star", icon = "Interface\\Icons\\Spell_Holy_SealOfMight", name = "Star" },
    { key = "bag", icon = "Interface\\Icons\\INV_Misc_Bag_08", name = "Bag" },
    { key = "food", icon = "Interface\\Icons\\INV_Misc_Food_14", name = "Food" },
    { key = "potion", icon = "Interface\\Icons\\INV_Potion_51", name = "Potion" },
    { key = "rune", icon = "Interface\\Icons\\INV_Misc_Rune_01", name = "Rune" },
    { key = "speed", icon = "Interface\\Icons\\Spell_Nature_Swiftness", name = "Speed" },
    { key = "horse", icon = "Interface\\Icons\\Ability_Mount_RidingHorse", name = "Mount" },
    { key = "key", icon = "Interface\\Icons\\INV_Misc_Key_03", name = "Key" },
    { key = "map", icon = "Interface\\Icons\\INV_Misc_Map_01", name = "Map" },
    { key = "heal", icon = "Interface\\Icons\\Spell_Holy_Heal", name = "Heal" },
    { key = "fire", icon = "Interface\\Icons\\Spell_Fire_Fire", name = "Fire" },
    { key = "frost", icon = "Interface\\Icons\\Spell_Frost_FrostBolt02", name = "Frost" },
    { key = "shadow", icon = "Interface\\Icons\\Spell_Shadow_ShadowBolt", name = "Shadow" },
    { key = "nature", icon = "Interface\\Icons\\Spell_Nature_Lightning", name = "Lightning" },
    { key = "holy", icon = "Interface\\Icons\\Spell_Holy_HolyBolt", name = "Light" },
    { key = "shout", icon = "Interface\\Icons\\Ability_Warrior_BattleShout", name = "Shout" },
    { key = "stealth", icon = "Interface\\Icons\\Ability_Stealth", name = "Stealth" },
    { key = "dragon", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", name = "Dragon" },
    { key = "gem", icon = "Interface\\Icons\\INV_Misc_Gem_Ruby_01", name = "Gem" },
    { key = "ring", icon = "Interface\\Icons\\INV_Jewelry_Ring_03", name = "Ring" },
    { key = "coin", icon = "Interface\\Icons\\INV_Misc_Coin_01", name = "Coin" },
    { key = "herb", icon = "Interface\\Icons\\INV_Misc_Herb_10", name = "Herb" },
    { key = "pick", icon = "Interface\\Icons\\INV_Pick_02", name = "Pick" },
    { key = "chicken", icon = "Interface\\Icons\\Spell_Magic_PolymorphChicken", name = "Chicken" },
    { key = "question", icon = "Interface\\Icons\\INV_Misc_QuestionMark", name = "Question mark" },
    { key = "bow", icon = "Interface\\Icons\\INV_Weapon_Bow_07", name = "Bow" },
    { key = "staff", icon = "Interface\\Icons\\INV_Staff_08", name = "Staff" },
    { key = "axe", icon = "Interface\\Icons\\INV_Axe_04", name = "Axe" },
    { key = "mace", icon = "Interface\\Icons\\INV_Mace_01", name = "Mace" },
    { key = "helm", icon = "Interface\\Icons\\INV_Helmet_03", name = "Helm" },
    { key = "fish", icon = "Interface\\Icons\\INV_Misc_Fish_02", name = "Fish" },
    { key = "bandage", icon = "Interface\\Icons\\INV_Misc_Bandage_15", name = "Bandage" },
    { key = "scroll", icon = "Interface\\Icons\\INV_Scroll_03", name = "Scroll" },
    { key = "skull", icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", name = "Skull" },
}
local function wheelStore(make)
    local DB = DUI.DB
    local c = DB and DB.Character and DB.Character()
    if type(c) ~= "table" then return nil end
    if type(c.padWheels) ~= "table" then
        if not make then return nil end
        c.padWheels = {}
    end
    local group = DB.SpecGroup and DB.SpecGroup() or 1
    local w = c.padWheels[group]
    if type(w) ~= "table" or type(w.list) ~= "table" then
        if not make then return nil end
        w = { list = {}, next = 1 }
        c.padWheels[group] = w
    end
    return w
end
function PadExtra.Wheels()
    local w = wheelStore(false)
    return w and w.list or {}
end
function PadExtra.Wheel(id)
    if type(id) ~= "number" then return nil end
    for _, wheel in ipairs(PadExtra.Wheels()) do
        if wheel.id == id then return wheel end
    end
    return nil
end
PadExtra.WHEEL_MAX = 12
-- Named by their place in the list: Wheel 1, Wheel 2...
function PadExtra.WheelName(id)
    for i, wheel in ipairs(PadExtra.Wheels()) do
        if wheel.id == id then return string.format(L["Wheel %d"], i) end
    end
    return L["Wheel"]
end
-- The extra button a wheel is on ("LT + LB"), or nil.
PadExtra.SET_PRESS = { top = "", left = "LT + ", right = "RT + ", bottom = "LT + RT + " }
function PadExtra.WheelPlace(id)
    local t = store(false)
    if not t then return nil end
    local best
    for k, a in pairs(t) do
        if type(a) == "table" and a.kind == "wheel" and a.id == id then
            local set, key, page = string.match(k, "^(%a+)%.(%w+)@?(%d*)$")
            if set and PadExtra.SET_PRESS[set] and PadExtra.Has(set, key) then
                local text = PadExtra.SET_PRESS[set] .. key
                if page ~= "" then text = text .. " " .. string.format(L["(page %s)"], page) end
                if not best or text < best then best = text end
            end
        end
    end
    return best
end
function PadExtra.NewWheel()
    local w = wheelStore(true)
    if not w or #w.list >= PadExtra.WHEEL_MAX then return nil end
    local id = type(w.next) == "number" and w.next or (#w.list + 1)
    w.next = id + 1
    w.list[#w.list + 1] = { id = id, slots = {} }
    applySoon()
    return id
end
-- Gone from every extra button holding it too.
function PadExtra.RemoveWheel(id)
    local w = wheelStore(false)
    if not w then return false end
    for i, wheel in ipairs(w.list) do
        if wheel.id == id then
            table.remove(w.list, i)
            local t = store(false)
            for k, a in pairs(t or {}) do
                if type(a) == "table" and a.kind == "wheel" and a.id == id then t[k] = nil end
            end
            applySoon()
            return true
        end
    end
    return false
end
-- The action that puts a wheel on an extra button.
function PadExtra.WheelAction(id)
    if not PadExtra.Wheel(id) then return nil end
    return { kind = "wheel", id = id }
end
-- A wheel's picture: one picked on the Wheels page (a place's, or one of
-- WHEEL_ICONS), else its first filled place's.
function PadExtra.WheelIcon(id)
    local wheel = PadExtra.Wheel(id)
    if not wheel then return nil end
    local pick = wheel.icon
    local place = type(pick) == "string" and tonumber(string.match(pick, "^p(%d)$"))
    if place then
        local tex = PadExtra.Look(PadExtra.WheelSlot(id, place))
        if tex then return tex end
    end
    for _, c in ipairs(PadExtra.WHEEL_ICONS) do
        if c.key == pick then return c.icon end
    end
    for i = 1, PadExtra.WHEEL_SLOTS do
        local tex = PadExtra.Look(PadExtra.WheelSlot(id, i))
        if tex then return tex end
    end
    return PadExtra.WHEEL_ICON
end
function PadExtra.SetWheelIcon(id, key)
    local wheel = PadExtra.Wheel(id)
    if not wheel then return false end
    wheel.icon = (key ~= "first") and key or nil
    applySoon()
    return true
end
function PadExtra.WheelSlot(id, i)
    local wheel = PadExtra.Wheel(id)
    return wheel and type(wheel.slots) == "table" and valid(wheel.slots[i]) or nil
end
-- What's on the cursor onto a place (nil: emptied).
function PadExtra.PutWheel(id, i, action)
    local wheel = PadExtra.Wheel(id)
    if not wheel or type(i) ~= "number" or i < 1 or i > PadExtra.WHEEL_SLOTS then return false end
    action = valid(action)
    if action and action.kind == "wheel" then return false end
    if type(wheel.slots) ~= "table" then wheel.slots = {} end
    local copy = nil
    if action then
        copy = {}
        for k, v in pairs(action) do copy[k] = v end
    end
    wheel.slots[i] = copy
    applySoon()
    return true
end
function PadExtra.PutWheelCursor(id, i)
    local action = PadExtra.FromCursor()
    if not action then return false end
    return PadExtra.PutWheel(id, i, action)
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
    if not RU or type(c) ~= "table" or (type(c.padExtra) ~= "table" and type(c.padWheels) ~= "table") then return 0 end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(newID)
    local r = RU.RankOf(newID)
    if type(name) ~= "string" or not r or r < 2 then return 0 end
    local n = 0
    local function up(a)
        if type(a) == "table" and a.kind == "spell" and type(a.id) == "number" and a.id ~= newID
            and C_Spell.GetSpellName(a.id) == name and RU.RankOf(a.id) == r - 1 then
            a.id = newID
            n = n + 1
        end
    end
    for group, t in pairs(type(c.padExtra) == "table" and c.padExtra or {}) do
        if group ~= "v" and type(t) == "table" then
            for _, a in pairs(t) do up(a) end
        end
    end
    -- The player's wheels' places too.
    for _, w in pairs(type(c.padWheels) == "table" and c.padWheels or {}) do
        for _, wheel in ipairs(type(w) == "table" and type(w.list) == "table" and w.list or {}) do
            for _, a in pairs(type(wheel.slots) == "table" and wheel.slots or {}) do up(a) end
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
    elseif a.kind == "wheel" then
        return PadExtra.WheelIcon(a.id)
    end
    return a.icon
end

-- A count as a picture shows it: more than one, else nothing.
function PadExtra.CountText(count)
    if type(count) ~= "number" or DUI.IsSecret(count) or count <= 1 then return "" end
    return tostring(count)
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
    local itemCooldown = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown)
    if a and (a.kind == "item" or a.kind == "toy") and itemCooldown then
        local start, duration, enable = itemCooldown(a.id)
        if plain(start) and plain(duration) and duration > 0 and enable ~= 0 and enable ~= false then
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
    if a.kind == "game" or a.kind == "bind" then return nil end   -- a binding does it
    if a.kind == "wheel" then return "wheel", a.id end
    return "macro", nil, a.text
end

-- ---------------------------------------------------------------- the routers

local function padIndex(name)
    local G = C_GamePad
    if type(G) ~= "table" or type(G.ButtonBindingToIndex) ~= "function" then return 0 end
    local i = G.ButtonBindingToIndex(name)
    return type(i) == "number" and i >= 0 and i + 1 or 0
end

local sync, apply, trigMine     -- below
local glyphsHeld    -- the held set the stick pictures were last painted for

local followAll, tintAll     -- below

-- The one check for all eight, while this is on (keys is hidden when off, so it
-- stops): the triggers, the page, the held set, the pictures' sizes, and every
-- PadExtra.TINT_EVERY range and power.
local waited, tinted = 0, 0
local placed = 0
local wheelsSet = {}   -- the wheel ids whose places are on the header now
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
    placed = placed + PadExtra.POLL
    if placed >= PadExtra.WHEEL_PLACE_EVERY and not InCombatLockdown() and next(wheelsSet) then
        placed = 0
        DUI.SafeCall(PadExtra.PlaceWheels)
    end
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
        r:SetAttribute("dui-key", key)
        SecureHandlerWrapScript(r, "OnClick", header, PadExtra.ON_CLICK)
        SecureHandlerSetFrameRef(header, "router-" .. key, r)
        routers[key] = r
    end
    header:SetAttribute("_wclose", PadExtra.WHEEL_CLOSE)
    for _, d in ipairs(PadExtra.WHEEL_DIRS) do
        local b = CreateFrame("Button", PadExtra.WHEEL_DIR_BUTTON .. d, UIParent, "SecureActionButtonTemplate")
        b:RegisterForClicks("AnyDown", "AnyUp")
        b:SetAttribute("useOnKeyDown", false)
        b:SetAttribute("dui-dir", d)
        SecureHandlerWrapScript(b, "OnClick", header, PadExtra.WHEEL_DIR_CLICK)
    end
    SecureHandlerSetFrameRef(header, "wheel", PadExtra.BuildWheel())
    header:SetAttribute("dead", PadExtra.WHEEL_DEAD * PadExtra.WHEEL_DEAD)
end

-- Every set's action onto the routers. Out of a fight only.
apply = function()
    if not header then return end
    if InCombatLockdown() then return DUI.AfterCombat(apply, "padextra:apply") end
    local on = PadExtra.On()
    PadExtra.HookGameWheels()
    PadExtra.SyncAxis()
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
    -- Every wheel's places, read by the router holding one when it's let go.
    header:SetAttribute("rstick", PadExtra.RightStick())
    for _, id in ipairs(wheelsSet) do
        for i = 1, PadExtra.WHEEL_SLOTS do
            for _, part in ipairs({ "type", "value", "text" }) do
                header:SetAttribute("wheel-" .. id .. "-" .. i .. "-" .. part, nil)
            end
        end
    end
    wheelsSet = {}
    for _, wheel in ipairs(on and PadExtra.Wheels() or {}) do
        wheelsSet[#wheelsSet + 1] = wheel.id
        for i = 1, PadExtra.WHEEL_SLOTS do
            local a = PadExtra.WheelSlot(wheel.id, i)
            local kind, value, text
            if a then kind, value, text = secure(a) end
            local pre = "wheel-" .. wheel.id .. "-" .. i .. "-"
            header:SetAttribute(pre .. "type", kind)
            header:SetAttribute(pre .. "value", value)
            header:SetAttribute(pre .. "text", text)
        end
    end
    if trig then
        trigMine()
        trig:Execute([[ self:RunAttribute("_apply") ]])
    end
    PadExtra.Paint()
    PadExtra.PaintWheel()
    -- The Wheels page says where each wheel is.
    local P = DUI.OptionsPanel
    if P and P.IsShown and P.IsShown() and P.Refresh then DUI.SafeCall(P.Refresh) end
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
            for _, pad in pairs(PadExtra.STICKS) do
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
            local mine = cvar == PadExtra.AXIS_CVAR and "1" or "none"
            if GetCVar(cvar) == mine then SetCVar(cvar, v) end
        end
        root.padExtraEmulate = nil
    end
end
PadExtra.GiveBack = function() emulate(false) end

-- The sticks' tilts as keys, only while the player has a wheel (with the extras
-- on): what it was is kept with the others above and given back the same way.
local function axis(want)
    if type(GetCVar) ~= "function" or type(SetCVar) ~= "function" then return end
    local cvar = PadExtra.AXIS_CVAR
    if want then
        local v = GetCVar(cvar)
        if v == nil or v == "1" then return end
        local saved = emulateStore(true)
        if not saved then return end
        saved[cvar] = v
        SetCVar(cvar, "1")
    else
        local saved, root = emulateStore(false)
        if not (saved and saved[cvar] ~= nil) then return end
        if GetCVar(cvar) == "1" then SetCVar(cvar, saved[cvar]) end
        saved[cvar] = nil
        if not next(saved) then root.padExtraEmulate = nil end
    end
end
-- The game's own wheels (class and pet pop-ups: blessings, auras, pet orders)
-- close at any button press, and with the tilts as keys a tilt is one, so the
-- tilts go back to the stick while one of them is up.
PadExtra.GAME_WHEELS = { "GamepadSpellFlyout", "GamepadPetActionFlyout", "GamepadPetSpellFlyout" }
local function gameWheelUp()
    for _, name in ipairs(PadExtra.GAME_WHEELS) do
        local f = _G[name]
        if type(f) == "table" and f.IsShown and f:IsShown() then return true end
    end
    return false
end

-- In a fight only while the game lets an addon change it then.
local function axisSettable()
    if not InCombatLockdown() then return true end
    local info = C_CVar and C_CVar.GetCVarInfo
    if type(info) ~= "function" then return false end
    return select(6, info(PadExtra.AXIS_CVAR)) == false
end

function PadExtra.SyncAxis()
    if not axisSettable() then return end
    axis(PadExtra.On() and #PadExtra.Wheels() > 0 and not gameWheelUp())
end

local gameWheelsHooked = {}
function PadExtra.HookGameWheels()
    for _, name in ipairs(PadExtra.GAME_WHEELS) do
        local f = _G[name]
        if type(f) == "table" and f.HookScript and not gameWheelsHooked[f] then
            gameWheelsHooked[f] = true
            local sync = function() DUI.SafeCall(PadExtra.SyncAxis) end
            f:HookScript("OnShow", sync)
            f:HookScript("OnHide", sync)
        end
    end
end

-- On or off, from the setting, the controller mode and Daylight UI's bars.
-- Which keys are on the routers ("router") and which are left to the game's own
-- binding ("game").
local bound = {}

-- The game's own binding does a stick's press out of a fight: the set held up
-- now (by the triggers) has its start there, never changed (the no-trigger
-- set's autorun on L3 and ping wheel on R3).
local function gameOwns(key)
    local set = ns.PadBars.Read()
    if not PadExtra.DEFAULTS[set .. "." .. key] then return false end
    local t = store(false)
    return not (t and t[slot(set, key, applied)] ~= nil)
end

-- ... and through a fight, where the triggers can't be followed: every set on
-- this page has its start there, or nothing (an emptied one), and the set with
-- no trigger has its start.
local function fightOwns(key)
    local t = store(false) or {}
    for _, set in ipairs(PadExtra.SETS) do
        local v = t[slot(set, key, applied)]
        if not PadExtra.DEFAULTS[set .. "." .. key] then return false end
        if v or (set == "top" and v == false) then return false end
    end
    return true
end
PadExtra.FightOwns = fightOwns

local fighting = false   -- between PLAYER_REGEN_DISABLED and _ENABLED

-- What a set's key shows: what's on it, but in a fight the game's own (autorun)
-- only while the game still has the key, as that's what a press does.
function PadExtra.Shown(set, key)
    local a = PadExtra.Get(set, key, applied)
    if a and a.kind == "game" and fighting and not trig and bound[key] ~= "game" then return nil end
    return a
end

-- The game's own uses of a stick press: in a window of the game's that has the
-- D-pad (R3 sets how many to make in Professions, resets the character on
-- Inspect), on its menu wheel (R3 cancels a pick) and with LB held (L3 and R3
-- center and flip the camera). Daylight UI's own windows have none. While one is
-- up, out of a fight, both sticks are the game's whatever is put on them.
-- LB alone: the game's camera and targeting, with its own L3 (autorun) and R3
-- (ping) under it.
function PadExtra.LBAlone()
    local Pad = DUI.Pad
    if not (Pad and Pad.ReadState and Pad.Down) then return false end
    Pad.ReadState()
    return Pad.Down("PADLSHOULDER") and not (Pad.Down("PADLTRIGGER") or Pad.Down("PADRTRIGGER"))
end

function PadExtra.GameUses(triggers)
    local Pad = DUI.Pad
    local m = type(GamepadMode) == "table" and GamepadMode.FrameControlsManager or nil
    if type(m) == "table" and m.isUIFocused == true and type(m.GetActiveFrame) == "function" then
        local f = m:GetActiveFrame()
        -- The triggers step between the windows listed (a vendor and the bags),
        -- Daylight UI's too; only the game's own windows use the sticks.
        if f ~= nil and (triggers or not (Pad and Pad.Followed and Pad.Followed(f))) then return true end
    end
    local wheel = _G.GamepadRadial
    if type(wheel) == "table" and type(wheel.IsShown) == "function" and wheel:IsShown() then return true end
    -- LB alone frees the sticks; the triggers stay ours, for LB + a trigger (the
    -- class button's wheel, the extras) pressed in either order.
    if not triggers and PadExtra.LBAlone() then return true end
    return false
end

-- ---------------------------------------------------------------- the triggers

-- The game picks the set its D-pad and face buttons press from its own trigger
-- binding, and checks it again whenever something changes on its bars, by asking
-- whether the trigger key is down. An addon can't run that work for it in a
-- fight, so with the trigger keys taken here it is done here instead:
--   * a trigger held: the eight keys go to buttons of ours that pass each
--     press on to that set's own game buttons, and L3 / R3 to the routers where
--     that set has something of the player's (else the game's autorun and ping
--     wheel);
--   * no trigger: the sticks the same way for the set with no trigger, and,
--     once a trigger was used, the eight keys go to buttons of ours that pass
--     each press and release on (/click) to the game's button showing at that
--     moment: the top set's (with its interact, jump, back and menu buttons),
--     the LB / RB targeting bars' or the shortcuts bar's (LB + RB: paging). The
--     game may still believe a trigger is held, which these don't care about.
--     Under a vehicle or possess bar the keys are the game's again.
-- While one of the game's wheels (class buttons, a bar's spell group, the pet
-- menus) is up, a press of the eight keys only closes it, as B would be
-- expected to, instead of also pressing the button under it.
-- Out of a fight, while a game window has the D-pad, the bind prompt or another
-- piece holds the sticks, the triggers and keys are all the game's; while one of
-- Daylight UI's windows has it (bags, spellbook), the eight keys are.
PadExtra.FACE = 8           -- the D-pad and face buttons, in the game's order
PadExtra.TRIGGER_KEYS = { lt = "PADLTRIGGER", rt = "PADRTRIGGER" }
PadExtra.TRIGGER = "DaylightUIPadTrigger"   -- plus LT, RT
PadExtra.PASS = "DaylightUIPadPass"         -- plus 1 to 8
-- The game's controller wheels: the class buttons' and a bar's spell groups, the
-- hunter's and warlock's pet menus.
PadExtra.WHEELS = { "GamepadSpellFlyout", "GamepadPetActionFlyout", "GamepadPetSpellFlyout" }

-- The header's work for the triggers held now (its held-lt and held-rt).
PadExtra.TRIG_APPLY = [[
    local lt, rt = self:GetAttribute("held-lt"), self:GetAttribute("held-rt")
    self:ClearBindings()
    if self:GetAttribute("hold") then return end
    local set = (lt and rt and "bottom") or (lt and "left") or (rt and "right") or "top"
    local sticks = not (set == "top" and self:GetAttribute("lbalone"))
    if sticks and self:GetAttribute("cmd-" .. set .. "-L3") then
        self:SetBinding(true, self:GetAttribute("stick-L3"), self:GetAttribute("cmd-" .. set .. "-L3"))
    elseif sticks and self:GetAttribute("mine-" .. set .. "-L3") then
        self:SetBindingClick(true, self:GetAttribute("stick-L3"), self:GetAttribute("router-L3"))
    end
    if sticks and self:GetAttribute("cmd-" .. set .. "-R3") then
        self:SetBinding(true, self:GetAttribute("stick-R3"), self:GetAttribute("cmd-" .. set .. "-R3"))
    elseif sticks and self:GetAttribute("mine-" .. set .. "-R3") then
        self:SetBindingClick(true, self:GetAttribute("stick-R3"), self:GetAttribute("router-R3"))
    end
    if self:GetAttribute("cmd-" .. set .. "-LB") then
        self:SetBinding(true, self:GetAttribute("stick-LB"), self:GetAttribute("cmd-" .. set .. "-LB"))
    elseif self:GetAttribute("mine-" .. set .. "-LB") then
        self:SetBindingClick(true, self:GetAttribute("stick-LB"), self:GetAttribute("router-LB"))
    end
    if self:GetAttribute("cmd-" .. set .. "-RB") then
        self:SetBinding(true, self:GetAttribute("stick-RB"), self:GetAttribute("cmd-" .. set .. "-RB"))
    elseif self:GetAttribute("mine-" .. set .. "-RB") then
        self:SetBindingClick(true, self:GetAttribute("stick-RB"), self:GetAttribute("router-RB"))
    end
    local wk = self:GetAttribute("state-wheel")
    if wk and wk ~= "" then self:SetBindingClick(true, self:GetAttribute("stick-" .. wk), self:GetAttribute("router-" .. wk)) end
    local n = self:GetAttribute("face") or 0
    self:SetAttribute("set", set)
    if self:GetAttribute("uifocus") then return end
    if set ~= "top" then
        if self:GetAttribute("state-vehicle") == "1" then return end
        for i = 1, n do
            local k = self:GetAttribute("key-" .. i)
            if k then self:SetBindingClick(true, k, self:GetAttribute("pass-" .. i)) end
        end
        return
    end
    if self:GetAttribute("gamekeys") then return end
    for i = 1, n do
        local k = self:GetAttribute("key-" .. i)
        if k then self:SetBindingClick(false, k, self:GetAttribute("pass-" .. i)) end
    end
]]

-- A trigger's press or release.
PadExtra.TRIG_PRESS = [[
    local pad = GetGamePadState()
    local b = pad and pad.buttons
    local lt = b and b[owner:GetAttribute("lt")] and true or false
    local rt = b and b[owner:GetAttribute("rt")] and true or false
    if self:GetAttribute("which") == "lt" then lt = down and true or false else rt = down and true or false end
    if not lt and not rt then owner:SetAttribute("gamekeys", nil) end
    owner:SetAttribute("held-lt", lt or nil)
    owner:SetAttribute("held-rt", rt or nil)
    owner:RunAttribute("_apply")
]]

-- One of the eight keys: on to the held set's game button, or with no trigger
-- to the game's button showing. With one of the game's wheels up, nothing (the
-- wheel closes itself on any press).
PadExtra.PASS_PRESS = [[
    local i = self:GetAttribute("idx")
    local target
    if down then
        for n = 1, owner:GetAttribute("flys") or 0 do
            local f = owner:GetFrameRef("fly-" .. n)
            if f and f:IsShown() then
                self:SetAttribute("last", "wheel")
                return false
            end
        end
        local set = owner:GetAttribute("set")
        if set and set ~= "top" then target = owner:GetAttribute("btn-" .. set .. "-" .. i) or "none" end
        for n = 1, target and 0 or (owner:GetAttribute("bars") or 0) do
            local f = owner:GetFrameRef("bar-" .. n)
            if f and f:IsShown() then
                target = owner:GetAttribute("barbtn-" .. n .. "-" .. i) or "none"
                break
            end
        end
        if not target and owner:GetAttribute("state-vehicle") == "1" then target = "none" end
        if target == "none" then
            owner:SetAttribute("gamekeys", 1)
            owner:RunAttribute("_apply")
            self:SetAttribute("last", nil)
            return false
        end
        target = target or owner:GetAttribute("btn-top-" .. i)
        self:SetAttribute("last", target)
    else
        target = self:GetAttribute("last")
        self:SetAttribute("last", nil)
        if not target or target == "wheel" then return false end
    end
    self:SetAttribute("useOnKeyDown", down and true or false)
    self:SetAttribute("macrotext", "/click " .. target .. " LeftButton " .. (down and "true" or "false"))
]]

local function gameUnit()
    local f = _G.GamepadMainActionBarFrame
    local unit = type(f) == "table" and f.PageUnit or nil
    local bars = type(unit) == "table" and unit.actionBars or nil
    if type(bars) ~= "table" or type(bars.topBar) ~= "table" then return nil end
    return unit, bars
end

local function buttonName(bar, i)
    if type(bar) ~= "table" then return nil end
    local b
    if type(bar.GetActionButtonByIndex) == "function" then b = bar:GetActionButtonByIndex(i)
    elseif type(bar.actionButtons) == "table" then b = bar.actionButtons[i] end
    local name = type(b) == "table" and b.GetName and b:GetName() or nil
    return type(name) == "string" and name or nil
end

-- The header, our trigger buttons and the eight pass-on buttons. Out of a fight,
-- once the game's bars are there.
local function buildTriggers()
    if trig or InCombatLockdown() then return trig end
    local unit, bars = gameUnit()
    if not unit then return nil end
    local t = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    t:SetAttribute("lt", padIndex(PadExtra.TRIGGER_KEYS.lt))
    t:SetAttribute("rt", padIndex(PadExtra.TRIGGER_KEYS.rt))
    for key, pad in pairs(PadExtra.KEYS) do
        t:SetAttribute("stick-" .. key, pad)
        t:SetAttribute("router-" .. key, PadExtra.ROUTER .. key)
    end
    local others = type(unit.overrideBars) == "table" and unit.overrideBars or {}
    t:SetAttribute("bars", #others)
    for n, bar in ipairs(others) do
        t:SetFrameRef("bar-" .. n, bar)
        for i = 1, PadExtra.FACE do t:SetAttribute("barbtn-" .. n .. "-" .. i, buttonName(bar, i)) end
    end
    local flys = 0
    for _, name in ipairs(PadExtra.WHEELS) do
        local f = _G[name]
        if type(f) == "table" and type(f.IsShown) == "function" then
            flys = flys + 1
            t:SetFrameRef("fly-" .. flys, f)
        end
    end
    t:SetAttribute("flys", flys)
    t:SetAttribute("face", PadExtra.FACE)
    for i = 1, PadExtra.FACE do
        t:SetAttribute("key-" .. i, GetBindingKey("GAMEPADACTIONBUTTON" .. i))
        for set, name in pairs(ns.PadBars.BARS) do
            t:SetAttribute("btn-" .. set .. "-" .. i, buttonName(bars[name], i))
        end
        local p = CreateFrame("Button", PadExtra.PASS .. i, UIParent, "SecureActionButtonTemplate")
        p:RegisterForClicks("AnyDown", "AnyUp")
        p:SetAttribute("idx", i)
        p:SetAttribute("type", "macro")
        SecureHandlerWrapScript(p, "OnClick", t, PadExtra.PASS_PRESS)
        t:SetAttribute("pass-" .. i, p:GetName())
    end
    t:SetAttribute("_apply", PadExtra.TRIG_APPLY)
    -- A wheel held (state-wheel = its key) keeps that key on its router whatever
    -- the triggers do, so letting go of it reaches the wheel.
    t:SetAttribute("_onstate-wheel", [[ self:RunAttribute("_apply") ]])
    SecureHandlerSetFrameRef(header, "trig", t)
    t:SetAttribute("_onstate-vehicle", [[
        if newstate == "1" then self:SetAttribute("gamekeys", 1) end
        self:RunAttribute("_apply")
    ]])
    RegisterStateDriver(t, "vehicle", "[vehicleui][overridebar][possessbar] 1; 0")
    t:SetAttribute("gamekeys", 1)       -- the game's until a trigger is used
    t:SetAttribute("hold", 1)
    trigKeys = CreateFrame("Frame", nil, UIParent)
    for which, pad in pairs(PadExtra.TRIGGER_KEYS) do
        local b = CreateFrame("Button", PadExtra.TRIGGER .. string.upper(which), UIParent, "SecureActionButtonTemplate")
        b:RegisterForClicks("AnyDown", "AnyUp")
        b:SetAttribute("which", which)
        SecureHandlerWrapScript(b, "OnClick", t, PadExtra.TRIG_PRESS)
    end
    trig = t
    return trig
end

-- What each set has on this page, for the header: something of the player's
-- goes to the router, as does a stick they emptied; a stick's start (autorun,
-- the ping wheel) and an empty LB or RB are the game's own binding.
trigMine = function()
    if not trig then return end
    local t = store(false)
    for _, set in ipairs(PadExtra.SETS) do
        for key in pairs(PadExtra.KEYS) do
            local has = PadExtra.Has(set, key)
            local v = nil
            if has and t then v = t[slot(set, key, applied)] end   -- false: emptied
            if v == nil and has then v = PadExtra.DEFAULTS[set .. "." .. key] end
            local a = v and valid(v) or nil
            local mine, command
            if a and a.kind == "bind" then command = a.command
            elseif a and a.kind ~= "game" then mine = true
            elseif not a and has and PadExtra.STICKS[key] then mine = true end   -- empty: a stick does nothing
            trig:SetAttribute("mine-" .. set .. "-" .. key, mine or nil)
            trig:SetAttribute("cmd-" .. set .. "-" .. key, command)
        end
    end
end

local trigHeld = nil     -- true while the triggers are ours

-- Whether a window has the game's D-pad now (the game's or Daylight UI's).
function PadExtra.UIFocused()
    local m = type(GamepadMode) == "table" and GamepadMode.FrameControlsManager or nil
    return type(m) == "table" and m.isUIFocused == true
end

-- The eight keys left to the window that has the D-pad (free), the sticks with
-- no trigger to the game while LB alone is held (lb), or ours. Out of a fight.
local function freeKeys(free, lb)
    if not trig or InCombatLockdown() then return end
    free, lb = free and 1 or nil, lb and 1 or nil
    if trig:GetAttribute("uifocus") == free and trig:GetAttribute("lbalone") == lb then return end
    trig:SetAttribute("uifocus", free)
    trig:SetAttribute("lbalone", lb)
    trig:Execute([[ self:RunAttribute("_apply") ]])
end

-- The triggers ours (take) or the game's. Out of a fight only.
local function takeTriggers(take)
    if not trig or InCombatLockdown() then return end
    if take == trigHeld then return end
    trigHeld = take
    ClearOverrideBindings(trigKeys)
    if take then
        for which, pad in pairs(PadExtra.TRIGGER_KEYS) do
            SetOverrideBindingClick(trigKeys, true, pad, PadExtra.TRIGGER .. string.upper(which))
        end
        trig:SetAttribute("hold", nil)
    else
        trig:SetAttribute("hold", 1)
        trig:SetAttribute("gamekeys", 1)
    end
    trig:Execute([[
        self:SetAttribute("held-lt", nil)
        self:SetAttribute("held-rt", nil)
        self:RunAttribute("_apply")
    ]])
end
PadExtra.Taken = function() return trigHeld == true end

-- Each stick on its router or the game's binding. fight: a fight is starting
-- (the last moment a binding may move), so both go to the routers.
sync = function(force, fight)
    if not keys or not PadExtra.On() then return end
    -- Out of a fight the sticks wait while the bind prompt or another piece holds
    -- them (Pad.sticks[name] = true, like the window swap's R3).
    local held = DUI.Pad and (DUI.Pad.prompt or next(DUI.Pad.sticks or {}))
    if trig then
        -- The triggers' header does the sticks: here only whether it may.
        if not fight and InCombatLockdown() then return end
        if not fight then PadExtra.ClassSync() end
        takeTriggers(fight or not (held or PadExtra.GameUses(true)))
        freeKeys(PadExtra.UIFocused(), not fight and PadExtra.LBAlone())
        if fight or force then DUI.SafeCall(PadExtra.Paint) end
        return
    end
    if not fight and (InCombatLockdown() or held) then return end
    local uses = not fight and PadExtra.GameUses()
    local moved = false
    for key, pad in pairs(PadExtra.STICKS) do
        local mine
        if fight then mine = fightOwns(key) else mine = uses or gameOwns(key) end
        local want = mine and "game" or "router"
        if force or bound[key] ~= want then
            if want == "game" then
                SetOverrideBinding(keys, true, pad, nil)
            else
                SetOverrideBindingClick(keys, true, pad, routers[key]:GetName())
            end
            if bound[key] ~= want then moved = true end
            bound[key] = want
        end
    end
    -- A fight starting or ending changes which autorun pictures are true.
    if moved or fight then DUI.SafeCall(PadExtra.Paint) end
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
        buildTriggers()
        sync(true)
    else
        emulate(false)
        takeTriggers(false)
    end
    PadExtra.ClassSync()     -- the class buttons back when the extras go off
    apply()
end
PadExtra.Refresh = refresh
local refreshSoon = DUI.Soon(function() DUI.SafeCall(refresh) end)

-- ---------------------------------------------------------------- the pictures

local function drawTip(f)
    local a = PadExtra.Shown(f.set, f.key)
    if not GameTooltip then return end
    GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
    if a and a.kind == "spell" and GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(a.id)
    elseif a and (a.kind == "item" or a.kind == "toy") and GameTooltip.SetItemByID then
        GameTooltip:SetItemByID(a.id)
    else
        GameTooltip:SetText(a and ((a.kind == "text" or a.kind == "game" or a.kind == "bind") and L[a.name] or a.name) or L["Extra button"])
        local ink = DUI.Style.INK.TEXT
        if not a then
            GameTooltip:AddLine(L["Bind a spell or item here from its menu, or drop one on it."], ink[1], ink[2], ink[3], true)
        elseif a == PadExtra.AUTORUN then
            GameTooltip:AddLine(L["Until a spell or item is put here."], ink[1], ink[2], ink[3], true)
        elseif a == PadExtra.PING then
            GameTooltip:AddLine(L["Until a spell or item is put here. Opens the game's ping wheel."], ink[1], ink[2], ink[3], true)
        elseif a.kind == "bind" and a.command == "TOGGLEPINGSYSTEM" then
            GameTooltip:AddLine(L["Opens the game's ping wheel."], ink[1], ink[2], ink[3], true)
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

-- The cooldown's sweep and countdown numbers as on the controller bars' buttons
-- (their look: numbers on or off, color, place), the numbers sized down with the
-- picture.
function PadExtra.StyleCooldown(f)
    local Skin = ns.Skin
    if not (Skin and Skin.StyleCooldown and Skin.LookFor) then return end
    local L = Skin.LookFor("pad")
    DUI.SafeCall(Skin.StyleCooldown, f.cd, L)
    local fs = f.cd.GetCountdownFontString and f.cd:GetCountdownFontString()
    if type(fs) == "table" and fs.SetFont and type(L.cooldownSize) == "number" then
        local size = math.max(PadExtra.MIN_NUMBERS, math.floor(L.cooldownSize * PadExtra.SCALE + 0.5))
        DUI.SafeCall(fs.SetFont, fs, DUI.Style.FONT, size, DUI.Style.Outline())
    end
end
PadExtra.MIN_NUMBERS = 9    -- px, the smallest countdown that still reads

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
        -- LB and RB beyond their stick's picture.
        local by = f.beside or b
        if f.side < 0 then
            f:SetPoint("RIGHT", by, "LEFT", -PadExtra.GAP, 0)
        else
            f:SetPoint("LEFT", by, "RIGHT", PadExtra.GAP, 0)
        end
    else
        local v = f.low and "BOTTOM" or "TOP"
        local dy = f.low and -PadExtra.LIFT or PadExtra.LIFT
        if f.side < 0 then
            f:SetPoint(v .. "RIGHT", b, v .. "LEFT", -PadExtra.GAP, dy)
        else
            f:SetPoint(v .. "LEFT", b, v .. "RIGHT", PadExtra.GAP, dy)
        end
    end
end

local function buildRows()
    for _, set in ipairs(PadExtra.SETS) do
        local frame = ns.PadBars.Set(set)
        if frame and not rows[set] then
            local row = { spots = {}, byKey = {} }
            -- Every key the set can have: one left to a class button now may be
            -- freed later (Game's class buttons), so its picture is made and hidden.
            for _, key in ipairs(PadExtra.ORDER) do
                if PadExtra.STICKS[key] or set ~= "top" then
                    local f = makeSpot(frame, set, key)
                    f.side, f.low = PadExtra.OVER[key].side, PadExtra.OVER[key].low
                    row.spots[#row.spots + 1] = f
                    row.byKey[key] = f
                end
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
                f.beside = over.next and row.byKey[over.next] or nil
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
    if on then DUI.SafeCall(PadExtra.PlaceWheels) end
    for _, row in pairs(rows) do
        row:SetShown(on)
        if on then
            for _, f in ipairs(row.spots) do
                f:SetShown(PadExtra.Has(f.set, f.key))
                local a = PadExtra.Shown(f.set, f.key)
                local tex, count = PadExtra.Look(a)
                f.icon:SetTexture(tex)
                f.icon:SetShown(tex ~= nil)
                f:SetAlpha(a and 1 or PadExtra.EMPTY)
                f.count:SetText(PadExtra.CountText(count))
                DUI.SafeCall(PadExtra.Sweep, f.cd, a)
                if a then tint(f, a) end
            end
        end
    end
    if on then
        PadExtra.PaintGlyphs()
        -- The look may have changed since (numbers on or off, their color).
        for _, row in pairs(rows) do
            for _, f in ipairs(row.spots) do PadExtra.StyleCooldown(f) end
        end
    end
end
local paintSoon = DUI.Soon(function() DUI.SafeCall(PadExtra.Paint) end)

-- ---------------------------------------------------------------- a wheel on screen

-- The wheel held up: laid out as the game's spell wheels (eight places round a
-- middle) and dressed as Daylight UI dresses those (PadWheel.DressFlyout), over
-- the button it is on. Shown and hidden by the routers (secure, so in a fight
-- too); its pictures and the place the right stick points at are drawn here.
-- While it is up the right stick picks, it doesn't turn the camera.
local wheelFrame

-- The place a stick at x, y points at (1 at the top, clockwise), or nil.
function PadExtra.WheelPick(x, y)
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    if x * x + y * y < PadExtra.WHEEL_DEAD * PadExtra.WHEEL_DEAD then return nil end
    local a = math.atan2(x, y)
    if a < 0 then a = a + 2 * math.pi end
    return math.floor(a / (math.pi / 4) + 0.5) % 8 + 1
end

local function dressed() return ns.PadWheel and ns.PadWheel.FlyBack and ns.PadWheel.FlyBack(wheelFrame) end

local function paintWheelPick(f, i)
    f.pick = i
    for n, c in ipairs(f.cells) do c.isSelected = n == i end
    f.selection = i and f.cells[i] or nil
    if dressed() then return end   -- the themed look lights it (PadWheel's flyout look)
    for n, c in ipairs(f.cells) do
        c:SetScale(n == i and 1.2 or 1)
    end
end

-- Each place's picture, item count and cooldown, as the extra buttons show theirs.
local function paintCells(f)
    local id = tonumber(f:GetAttribute("wheel"))
    for i, c in ipairs(f.cells) do
        local a = id and PadExtra.WheelSlot(id, i) or nil
        local tex, count = PadExtra.Look(a)
        c.icon:SetTexture(tex)
        c.icon:SetShown(tex ~= nil)
        local empty = ns.PadWheel and ns.PadWheel.EmptyAlpha and ns.PadWheel.EmptyAlpha() or PadExtra.WHEEL_EMPTY
        c:SetAlpha(tex and 1 or empty)
        c:SetShown(tex ~= nil or empty > 0)
        c.Count:SetText(PadExtra.CountText(count))
        DUI.SafeCall(PadExtra.Sweep, c.cooldown, a)
    end
end

local function paintWheel(f)
    paintCells(f)
    paintWheelPick(f, nil)
    if ns.PadWheel and ns.PadWheel.DressFlyout then DUI.SafeCall(ns.PadWheel.DressFlyout, f) end
    f.disc:SetShown(not dressed())
end
PadExtra.PaintWheel = function() if wheelFrame and wheelFrame:IsShown() then paintWheel(wheelFrame) end end
-- A cooldown starting or the bags changing while a wheel is up: its places
-- follow, the place pointed at stays.
PadExtra.RefreshWheel = function() if wheelFrame and wheelFrame:IsShown() then paintCells(wheelFrame) end end

function PadExtra.BuildWheel()
    if wheelFrame then return wheelFrame end
    local Style = DUI.Style
    local r, cell = PadExtra.WHEEL_RADIUS, PadExtra.WHEEL_CELL
    local size = 2 * r + cell
    local f = CreateFrame("Frame", "DaylightUIPadCustomWheel", UIParent, "SecureHandlerBaseTemplate")
    f:SetFrameStrata("DIALOG")
    f:SetSize(size, size)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:Hide()
    -- Only while the themed look is off: a plain disc.
    f.disc = f:CreateTexture(nil, "BACKGROUND")
    f.disc:SetPoint("CENTER")
    f.disc:SetSize(size + 16, size + 16)
    f.disc:SetTexture(DUI.MEDIA .. "shape-circle.png")
    local fill = Style.BackColor(nil)
    f.disc:SetVertexColor(fill[1], fill[2], fill[3], Style.BackAlpha(nil))
    f.cells, f.buttons = {}, {}
    for i = 1, PadExtra.WHEEL_SLOTS do
        local c = CreateFrame("Button", nil, f)
        c:SetSize(cell, cell)
        local a = (i - 1) * math.pi / 4
        c:SetPoint("CENTER", f, "CENTER", math.floor(r * math.sin(a) + 0.5), math.floor(r * math.cos(a) + 0.5))
        c:EnableMouse(false)
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetAllPoints()
        c.cooldown = CreateFrame("Cooldown", nil, c, "CooldownFrameTemplate")
        c.cooldown:SetAllPoints(c.icon)
        -- How many of an item are in the bags (water, potions), over the sweep:
        -- the wheels' look sizes, colors and places it as the bars' counts.
        c.top = CreateFrame("Frame", nil, c)
        c.top:SetAllPoints()
        c.top:SetFrameLevel(c.cooldown:GetFrameLevel() + 2)
        c.Count = Style.Text(c.top, Style.SIZE.small, "RIGHT")
        c.Count:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -2, 2)
        f.cells[i] = c
        f.buttons[i] = c
    end
    -- The right stick: shows the place it points at, and turns no camera meanwhile.
    -- It keeps the stick (never passes it on): its own frame, apart from the one
    -- below, which passes every button on.
    local listen = CreateFrame("Frame", nil, f)
    listen:SetAllPoints()
    if listen.EnableGamePadStick then listen:EnableGamePadStick(true) end
    if listen.SetPropagateKeyboardInput then listen:SetPropagateKeyboardInput(false) end
    listen:SetScript("OnGamePadStick", function(_, stick, x, y)
        if stick == "Camera" then
            local i = PadExtra.WheelPick(x, y)
            local was = f.pick
            if i ~= was then paintWheelPick(f, i) end
            -- The bind prompt's wheel: a tilt let go puts it on, as using does.
            if was and not i and f.onFlick then DUI.SafeCall(f.onFlick, was) end
            return false
        end
        return true
    end)
    -- Any other button puts a wheel away, as the game's do (out of a fight: in
    -- one only its own button and the stick do).
    local buttons = CreateFrame("Frame", nil, f)
    buttons:SetAllPoints()
    buttons:EnableGamePadButton(true)
    if buttons.SetPropagateKeyboardInput then buttons:SetPropagateKeyboardInput(true) end
    buttons:SetScript("OnGamePadButtonDown", function(self, k)
        if f.onFlick or InCombatLockdown() or not header then return end
        local key = header:GetAttribute("wkey")
        if not key or k == PadExtra.KEYS[key] or string.find(k, "STICK", 1, true) then return end
        SecureHandlerExecute(header, [[ self:RunAttribute("_wclose") ]])
    end)
    f:HookScript("OnShow", function(self)
        DUI.SafeCall(paintWheel, self)
        if DUI.Sound then DUI.Sound.Play("open") end
    end)
    f:HookScript("OnAttributeChanged", function(self, name)
        if name == "wheel" and self:IsShown() then DUI.SafeCall(paintWheel, self) end
    end)
    wheelFrame = f
    -- Dressed now, out of a fight: a button first dressed in one waits for its end.
    if ns.PadWheel and ns.PadWheel.DressFlyout then DUI.SafeCall(ns.PadWheel.DressFlyout, f) end
    return f
end

-- Where a set's key's wheel opens: over its picture, kept on the screen. In the
-- wheel's own units, from the screen's bottom left. Out of a fight only.
function PadExtra.WheelSpot(set, key)
    local f = PadExtra.BuildWheel()
    local row = rows[set]
    local spot = row and row.byKey and row.byKey[key]
    local fs = f:GetEffectiveScale()
    local W, H = UIParent:GetWidth() * UIParent:GetEffectiveScale() / fs, UIParent:GetHeight() * UIParent:GetEffectiveScale() / fs
    local x, y
    if spot and spot.GetCenter then
        local cx, cy = spot:GetCenter()
        if cx and cy then
            local ss = spot:GetEffectiveScale()
            x, y = cx * ss / fs, cy * ss / fs
        end
    end
    x, y = x or W / 2, y or H / 2
    local half = (f:GetWidth() or 0) / 2 + 12
    x = math.max(half, math.min(W - half, x))
    y = math.max(half, math.min(H - half, y))
    return math.floor(x + 0.5), math.floor(y + 0.5)
end

-- Every set's key's spot onto the header, read by the router opening a wheel.
-- A wheel opens while its set is held up (bigger, moved), so a set's spots are
-- taken while it is held; until it has been, at rest. Kept up to date (tick),
-- and once more as a fight starts, when nothing may change any more.
local wheelSpots = {}   -- set -> true once taken while held
local function placeWheels()
    if not header or InCombatLockdown() then return end
    local held = ns.PadBars.Held and ns.PadBars.Held()
    for _, set in ipairs(PadExtra.SETS) do
        local now = set == held
        if now or not wheelSpots[set] then
            if now then wheelSpots[set] = true end
            for key in pairs(PadExtra.KEYS) do
                local x, y = PadExtra.WheelSpot(set, key)
                local ax, ay = "wx-" .. set .. "-" .. key, "wy-" .. set .. "-" .. key
                if header:GetAttribute(ax) ~= x then header:SetAttribute(ax, x) end
                if header:GetAttribute(ay) ~= y then header:SetAttribute(ay, y) end
            end
        end
    end
end
PadExtra.PlaceWheels = placeWheels
PadExtra.WHEEL_PLACE_EVERY = 0.25   -- seconds between two looks at the spots

-- The bind prompt's wheel: put up over its button, the right stick picking; let
-- go, the place picked (nil: none). Out of a fight only.
function PadExtra.WheelOpen(id, set, key, onFlick)
    if InCombatLockdown() or not PadExtra.Wheel(id) then return false end
    local f = PadExtra.BuildWheel()
    f.onFlick = onFlick
    local x, y = PadExtra.WheelSpot(set, key)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    f:SetAttribute("wheel", id)
    f:Show()
    return true
end
-- The place pointed at now; put away unless keep (and nothing is pointed at).
function PadExtra.WheelClose(keep)
    if not wheelFrame then return nil end
    local i = wheelFrame.pick
    if keep and not i then return nil end
    wheelFrame.onFlick = nil
    if not InCombatLockdown() then wheelFrame:Hide() end
    return i
end

-- The right stick's place in the game's stick list (GetGamePadState().sticks).
function PadExtra.RightStick()
    local G = C_GamePad
    if type(G) == "table" and type(G.StickIndexToConfigName) == "function" then
        for i = 0, 3 do
            if G.StickIndexToConfigName(i) == "Camera" then return i + 1 end
        end
    end
    return 2
end

-- ---------------------------------------------------------------- the bind prompt

-- Pad.BindAction's prompt: L3 / R3 put the action on the set the triggers pick.
Pad.Extra = {
    On = function() return PadExtra.On() end,
    Has = function(set, key) return PadExtra.Has(set, key) end,
    Put = function(set, key, page) return PadExtra.PutCursor(set, key, page) end,
    -- One of the game's commands (PadExtra.Command), not the cursor.
    PutAction = function(set, key, action, page) return PadExtra.Put(set, key, action, page) end,
    -- Emptied from the prompt's clear mode: really empty, not the game's own.
    Clear = function(set, key, page) return PadExtra.Put(set, key, nil, page) end,
    Rebind = function() refresh() end,
    -- The wheel on a set's key, if one is: the prompt then fills its places.
    WheelOn = function(set, key, page)
        local a = PadExtra.Get(set, key, page)
        return a and a.kind == "wheel" and a.id or nil
    end,
    WheelOpen = function(id, set, key, onFlick) return PadExtra.WheelOpen(id, set, key, onFlick) end,
    WheelClose = function(keep) return PadExtra.WheelClose(keep) end,
    PutWheel = function(id, i) return PadExtra.PutWheelCursor(id, i) end,
    ClearWheel = function(id, i) return PadExtra.PutWheel(id, i, nil) end,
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
    if path == "padBars.extra" or path == "padBars.enabled" or path == "padBars.classButtons" or string.find(path, "^padBars%.sets%.") then refreshSoon() end
end)
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "GAME_PAD_CONFIGS_CHANGED", "GAME_PAD_CONNECTED" }) do
    DUI.RegisterEvent(event, refreshSoon)
end
-- The game's Shift, Ctrl and Alt settings go back at every logout and reload
-- (the next login takes them again while this is on).
DUI.RegisterEvent("PLAYER_LOGOUT", function()
    DUI.SafeCall(emulate, false)
end)
-- A fight starts: the sticks go where they stay for it while that is still
-- allowed (each to its router unless this page has nothing put on it).
DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    DUI.SafeCall(PadExtra.PlaceWheels)
    fighting = true
    DUI.SafeCall(sync, false, true)
end)
DUI.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    fighting = false
    DUI.SafeCall(sync)
    DUI.SafeCall(PadExtra.Paint)
end)
-- Moving our own override bindings fires UPDATE_BINDINGS too: only the routers'
-- trigger buttons are read again then, not the bindings.
-- A class button comes or goes with what's learned: its shoulder with it.
for _, event in ipairs({ "ACTIVE_TALENT_GROUP_CHANGED", "UPDATE_MACROS", "UPDATE_BINDINGS", "LEARNED_SPELL_IN_SKILL_LINE" }) do
    DUI.RegisterEvent(event, applySoon)
end
for _, event in ipairs({ "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED", "SPELLS_CHANGED" }) do
    DUI.RegisterEvent(event, function()
        if not PadExtra.On() then return end
        paintSoon()
        DUI.SafeCall(PadExtra.RefreshWheel)
    end)
end
for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "SPELL_UPDATE_USABLE" }) do
    DUI.RegisterEvent(event, function() if PadExtra.On() then DUI.SafeCall(tintAll) end end)
end
