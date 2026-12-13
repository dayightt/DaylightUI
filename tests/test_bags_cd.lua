local stub = require("stub")

-- The bag slots' cooldown numbers, and the game's bag standing in on a controller in a fight.
-- The bag world below is the one tests/test_bags_game.lua builds.

-- A fake bag world: bag sizes and what's in them, the game's bag windows
-- and open/close functions, and a stand-in for the game's bag button
-- template that records what the game's update calls did.
local world

local function setup(opts)
    opts = opts or {}
    world = {
        sizes = { [0] = 16, [1] = 12, [2] = 0, [3] = 0, [4] = 0, [5] = 4 },
        items = { [0] = {}, [1] = {}, [5] = {} },
        open = false, closeAll = 0, searched = nil, sorted = 0, keyring = opts.keyring, keyringSize = opts.keyringSize,
    }
    world.items[0][1] = { iconFileID = 101, stackCount = 5, quality = 3, hyperlink = "|Hitem:1|h" }
    world.items[0][2] = { iconFileID = 102, stackCount = 1, quality = 0, hyperlink = "|Hitem:2|h" }
    world.items[5][1] = { iconFileID = 501, stackCount = 2, quality = 1, hyperlink = "|Hitem:5|h" }
    world.items[0][4] = { iconFileID = 104, stackCount = 1, quality = 2, hyperlink = "|Hitem:4|h", isBound = false }
    world.items[0][5] = { iconFileID = 105, stackCount = 1, quality = 2, hyperlink = "|Hitem:6|h", isBound = true }
    world.items[0][6] = { iconFileID = 106, stackCount = 1, quality = 2, hyperlink = "|Hitem:7|h" }
    -- Bind types by link: 2 on equip, 3 on use. Item 7 isn't loaded yet.
    world.bind = { ["|Hitem:4|h"] = 2, ["|Hitem:6|h"] = 2, ["|Hitem:1|h"] = 1 }
    world.sets = { ["0:4"] = true }
    _G.Constants = _G.Constants or {}
    Constants.InventoryConstants = { NumBagSlots = 4, NumReagentBagSlots = 1 }
    _G.KEYRING_CONTAINER = -2
    world.sizes[-2] = 6
    -- The keyring holds more slots than a character has unlocked. The game only
    -- shows GetKeyRingSize() of them (ContainerFrame_GetContainerNumSlots) and
    -- puts its padlock on any button past that (UpdateExtended).
    _G.GetKeyRingSize = function() return world.keyringSize or world.sizes[-2] end
    _G.C_ActionBar = _G.C_ActionBar or {}
    C_ActionBar.ShouldShowKeyring = function() return world.keyring == true end
    _G.GetCVarBool = function() return true end
    _G.C_Container = {
        GetContainerNumSlots = function(id) return world.sizes[id] or 0 end,
        GetContainerItemInfo = function(bag, slot) return world.items[bag] and world.items[bag][slot] end,
        GetContainerItemQuestInfo = function() return {} end,
        GetContainerNumFreeSlots = function(bag)
            local n = 0
            for s = 1, world.sizes[bag] or 0 do if not (world.items[bag] and world.items[bag][s]) then n = n + 1 end end
            return n, (world.family or {})[bag] or 0
        end,
        HasContainerItem = function(bag, slot) return world.items[bag] and world.items[bag][slot] ~= nil end,
        GetContainerItemCooldown = function(bag, slot)
            local c = world.cooldowns and world.cooldowns[bag .. ":" .. slot]
            if c then return c[1], c[2], c[3] end
            return 0, 0, 1
        end,
        SetItemSearch = function(t) world.searched = t end,
        SortBags = function() world.sorted = world.sorted + 1 end,
        ContainerIDToInventoryID = function(id) return 30 + id end,
        GetContainerItemEquipmentSetInfo = function(bag, slot) return world.sets[bag .. ":" .. slot] == true, "" end,
    }
    _G.C_Item = _G.C_Item or {}
    C_Item.GetItemInfo = function(link)
        local bt = world.bind[link]
        if bt == nil then return nil end
        return "name", link, 2, 10, 1, "Armor", "Cloth", 1, "", 1, 1, 4, 1, bt
    end
    _G.C_Item = _G.C_Item or {}
    C_Item.GetItemQualityColor = function(q) return 0.1 * q, 0.5, 0.9 end
    _G.GetMoney = function() return 9592 end
    _G.GetMoneyString = function(m) return "money:" .. m end
    -- Colorblind mode makes the money helper hand back the game's text, so the
    -- tests below can read the amount ("money:9592").
    _G.ENABLE_COLORBLIND_MODE = "1"
    -- The game's bag windows, and its open/close functions.
    _G.NUM_CONTAINER_FRAMES = 7
    CreateFrame("Frame", "ContainerFrameCombinedBags", UIParent):Hide()
    for i = 1, 7 do CreateFrame("Frame", "ContainerFrame" .. i, UIParent) end
    -- The game counts a bag as open when its window is shown (IsBagOpen), and keeps
    -- who opened the bags in a file local, FRAME_THAT_OPENED_BAGS (ContainerFrame.lua).
    -- Written while addon code runs, that local stays tainted for good. The game
    -- reads it on every CloseAllBags(frame), and everything after that read fails
    -- (UseAction and the controller code, in taint logs).
    local combined = ContainerFrameCombinedBags
    _G.IsAnyBagOpen = function() return combined:IsShown() end
    -- Called from addon code, OpenAllBags runs all of the game's bag code tainted
    -- (ContainerFrame_GenerateFrame: its windows, settings manager and anchors), and
    -- the game later refused SetPreferredGamepadInteractTarget. Counted per call.
    world.openAll = 0
    _G.OpenAllBags = function(frame)
        world.openAll = world.openAll + 1
        if frame then world.opener = frame:GetName() end
        combined:Show()
    end
    _G.CloseAllBags = function() world.opener = nil; world.closeAll = world.closeAll + 1; combined:Hide() end
    _G.ToggleAllBags = function() combined:SetShown(not combined:IsShown()) end
    for _, n in ipairs({ "OpenBackpack", "CloseBackpack", "ToggleBackpack", "OpenBag", "CloseBag", "ToggleBag" }) do
        _G[n] = function() end
    end
    -- The controller radial's Bags slice (GamepadRadial.lua, ContainerFrame.lua):
    -- a bare Hide of the combined bag, or OpenBackpack.
    _G.ToggleBackpack_Combined = function()
        if combined:IsShown() then combined:Hide() else combined:Show() end
    end
    -- The template: the game's update methods, recorded.
    local create = CreateFrame
    _G.CreateFrame = function(kind, name, parent, template)
        local f = create(kind, name, parent, template)
        if template == "ContainerFrameItemButtonTemplate" then
            f.icon = f:CreateTexture()
            f.Count = f:CreateFontString()
            -- The quality frame sits centered on the button (ItemButtonTemplate.xml).
            f.IconBorder = f:CreateTexture()
            f.IconBorder:SetPoint("CENTER")
            -- The template's own SetAlpha (ItemButtonMixin) passes the alpha on to its
            -- icon, quality frame and count, never the button itself.
            function f:SetAlpha(a)
                self.icon:SetAlpha(a); self.IconBorder:SetAlpha(a); self.Count:SetAlpha(a)
            end
            f.JunkIcon = f:CreateTexture()
            f.UpgradeIcon = f:CreateTexture()
            f.calls = {}
            for _, m in ipairs({ "SetHasItem", "SetItemButtonTexture", "UpdateExtended", "UpdateQuestItem", "UpdateNewItem",
                                 "UpdateJunkItem", "UpdateItemContextMatching", "UpdateCooldown", "SetReadable",
                                 "CheckUpdateTooltip", "SetMatchesSearch" }) do
                f[m] = function(self, ...) self.calls[m] = { ... } end
            end
            -- The game's SetItemButtonTexture puts the whole picture back on every
            -- call (ItemButtonTemplate.lua: SetTexCoord(0, 1, 0, 1)).
            function f:SetItemButtonTexture(...)
                self.calls.SetItemButtonTexture = { ... }
                self.icon:SetTexCoord(0, 1, 0, 1)
            end
            -- The game's UpdateCooldown colors the icon on every call: white, or dim
            -- gray while the item can't be used yet (ContainerFrame.lua, SetItemButtonTextureVertexColor).
            function f:UpdateCooldown(...)
                self.calls.UpdateCooldown = { ... }
                self:SetHasItem(...)
                if ... then self.icon:SetVertexColor(1, 1, 1) end
            end
            -- The template's key (ContainerFrame.xml) and the two fields the game's
            -- controller code reads straight off a bag button (ContainerFrame.lua:
            -- SetHasItem, SetReadable, and UpdateCooldown calls SetHasItem). A field
            -- keeps the taint of whoever ran the method that wrote it.
            f.buttonContext = "ButtonContext_ContainerFrameItemButton"
            function f:SetHasItem(has)
                self.calls.SetHasItem = { has }
                self.hasItem = has and 1 or nil
                if (stub.inSecure or 0) == 0 then stub.Mark(self, "hasItem", "DaylightUI_Bags") end
            end
            function f:SetReadable(readable)
                self.calls.SetReadable = { readable }
                self.readable = readable
                if (stub.inSecure or 0) == 0 then stub.Mark(self, "readable", "DaylightUI_Bags") end
            end
            function f:HasItem() return self.hasItem end
            function f:IsReadable() return self.readable end
            function f:GetBagID() return self.bagID or self:GetParent():GetID() end
            -- The new-item shimmer: UpdateNewItem starts the sweep and the pulse, like the game's.
            f.flash = f:CreateTexture()
            f.NewItemTexture = f:CreateTexture()
            f.NewItemTexture:SetAlpha(0)
            -- Art the template sizes on its own (ContainerFrame.xml) for its 37 px
            -- slot. The button's size never reaches it.
            f.NewItemTexture:SetSize(44, 44)
            f.IconQuestTexture = f:CreateTexture()
            f.IconQuestTexture:SetSize(37, 38)
            f.Cooldown = CreateFrame("Cooldown", nil, f)
            -- What the client writes its countdown numbers with (SetCountdownFormatter).
            function f.Cooldown:SetCountdownFormatter(x) self.formatter = x end
            local countdown = f.Cooldown:CreateFontString()
            f.Cooldown.GetCountdownFontString = function() return countdown end
            for _, k in ipairs({ "flashAnim", "newitemglowAnim" }) do
                local a = { playing = false }
                function a:Play() self.playing = true end
                function a:Stop() self.playing = false; f.NewItemTexture:SetAlpha(0) end
                function a:IsPlaying() return self.playing end
                f[k] = a
            end
            local rec = f.UpdateNewItem
            f.UpdateNewItem = function(self, ...)
                rec(self, ...)
                self.NewItemTexture:Show(); self.flash:Show()
                self.flashAnim:Play(); self.newitemglowAnim:Play()
            end
            -- No SplitStack here. The game sets it on every shift-click
            -- (OnModifiedClick in ContainerFrame.lua), see shiftSplit below.
        end
        return f
    end
    -- The game's split box (StackSplitFrame.lua). OK hides it, then calls the
    -- owner's SplitStack, which the shift-click had just set.
    _G.StackSplitFrame = _G.StackSplitFrame or CreateFrame("Frame", "StackSplitFrame", UIParent)
    _G.StackSplitOkayButton_OnClick = function()
        StackSplitFrame:Hide()
        if StackSplitFrame.owner then StackSplitFrame.owner.SplitStack(StackSplitFrame.owner, StackSplitFrame.split) end
    end
    -- The viewer's plain item buttons have no recorder.
    _G.SetItemButtonQuality = function(b, q) if b.calls then b.calls.quality = q end end
    _G.SetItemButtonCount = function(b, n) if b.calls then b.calls.count = n end; b.count = n end
    _G.SetItemButtonDesaturated = function(b, v) b.calls.locked = v end
    _G.ClearItemButtonOverlay = function() end
    -- Cooldown.lua: a running cooldown is set, anything else cleared.
    _G.CooldownFrame_Set = function(cd, start, duration, enable)
        cd.set = (enable and enable ~= 0 and start > 0 and duration > 0) and { start, duration } or nil
    end
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    function GameTooltip:SetOwner() end
    function GameTooltip:SetInventoryItem() return true end
end

-- The plain grid unless categories are asked for. Most of these tests are about
-- the grid, and the categories view has its own.
-- The game stops at logout. A test that plays on afterwards puts back the
-- defaults the logout stripped from the saved profile.
local function carryOn() DaylightUI.DB.Fill(DaylightUI.DB.Active()) end

local function login(opts)
    stub.Load({ bags = true, before = function() setup(opts) end })
    stub.RunTimers()
    DaylightUI:Set("Bags", "view", opts and opts.view or "grid")
    stub.RunTimers()
    return stub.bags
end

local function open(ns)
    OpenAllBags()
    stub.RunTimers()
    return ns.window
end


-- A ticket: an item with an hour's cooldown (a sleeping bag, the Hearthstone) read
-- "1h" on its slot until the cooldown was over, with 12 minutes left by its tooltip.
-- The numbers are the client's own, written from the cooldown frame's formatter;
-- left to the client's default they held the hour. Each slot's Cooldown gets
-- Daylight UI's duration format (Style.DurationFormatter, the aura icons' one):
-- the client writes it from the time left as it runs, "13m" at 12:49.
T.test("bags: a slot's cooldown numbers count down in Daylight UI's duration format", function()
    local ns = login()
    world.cooldowns = { ["0:1"] = { 100, 3600, 1 } }
    local f = open(ns)
    ns.FillAll(); stub.RunTimers()
    local want = DaylightUI.Style.DurationFormatter()
    T.truthy(want, "the client's rule formatter exists here")
    local b = ns.Bags.Button(0, 1)
    T.eq(b.Cooldown.formatter, want, "the slot counts down in Daylight UI's format")
    local steps = want.steps
    local minutes
    for _, s in ipairs(steps) do if s.format == "%dm" then minutes = s end end
    T.truthy(minutes and minutes.threshold < 3600, "under an hour it reads in minutes")
    T.truthy(f:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game counts a cooldown's start in 32-bit milliseconds since the computer
-- started, so one begun before a restart (a 3-day Salt Shaker) comes back
-- 2^32 ms (~49.7 days) late. Seen in game: the slot read "3d" with 1h 49m left.
T.test("bags: a long cooldown begun before the computer restarted counts the time left", function()
    local ns = login()
    -- The game's own (Cooldown.lua), which the bag slots call.
    _G.CooldownFrame_Set = function(self, start, duration, enable)
        if enable and enable ~= 0 and start > 0 and duration > 0 then self:SetCooldown(start, duration) else self:Clear() end
    end
    local now = GetTime()
    local wrap = 2 ^ 32 / 1000
    local day3 = 3 * 86400
    local left = 6540   -- 1h 49m
    world.cooldowns = { ["0:1"] = { now - (day3 - left) + wrap, day3, 1 } }
    open(ns)
    stub.FireEvent("BAG_UPDATE_COOLDOWN"); stub.RunTimers()
    local cd = ns.Bags.Button(0, 1).Cooldown.__cooldown
    T.truthy(cd, "the sweep is set")
    T.near(cd[1] + cd[2] - now, left, 0.01, "it ends when the item is ready, not 49 days on")
    -- A cooldown that started this session is left as the game gave it.
    world.cooldowns = { ["0:1"] = { now - 10, 60, 1 } }
    stub.FireEvent("BAG_UPDATE_COOLDOWN"); stub.RunTimers()
    T.near(ns.Bags.Button(0, 1).Cooldown.__cooldown[1], now - 10, 0.001)
    _G.CooldownFrame_Set = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ---------------------------------------------------------------------
-- The controller in a fight. The game hands the D-pad to a window only from its
-- own code in a fight (FrameControlsManager FrameShown, wrapped by SecureHelper
-- with IsSecureOrOutOfCombatRestriction), and its combined bag lists itself from
-- its own OnShow (ContainerFrame.lua: EventRegistry "ContainerFrame.OpenBag", which
-- FrameControlsManager.lua answers with FrameShown(ContainerFrameCombinedBags)). An
-- OnShow runs only for a window that comes into view, never under the hidden parent.
-- ---------------------------------------------------------------------
local function padOn()
    local listed = {}
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    _G.GamepadMode = { FrameControlsManager = { shownFrames = {},
        FrameShown = function() end, FrameHidden = function() end } }
    -- The game's own OnShow/OnHide of its combined bag, run by the game's code
    -- (hooked here, so Daylight UI's own hook on it stays).
    ContainerFrameCombinedBags:HookScript("OnShow", function(self) listed[self] = true end)
    ContainerFrameCombinedBags:HookScript("OnHide", function(self) listed[self] = nil end)
    return listed
end

local function padOff()
    _G.InputUtil, _G.GamepadMode = nil, nil
end

local function wheel()   -- the radial's Bags
    ToggleBackpack_Combined()
    stub.RunTimers()
end

local function parkedGame(ns)
    return ContainerFrameCombinedBags:GetParent() == ns.OpenClose.hidden
end

T.test("bags on a controller: in a fight the wheel opens the game's own bag, which takes the D-pad; after it, Daylight UI's again", function()
    local listed
    local ns = login({})
    listed = padOn()
    stub.onReset[#stub.onReset + 1] = padOff
    T.truthy(parkedGame(ns), "parked out of a fight")
    stub.EnterCombat()
    T.falsy(parkedGame(ns), "a fight starts: the closed game bag is back under its own parent")
    wheel()
    T.truthy(ContainerFrameCombinedBags:IsVisible(), "the wheel opens the game's bag, on screen")
    T.truthy(listed[ContainerFrameCombinedBags], "listed for the D-pad by its own OnShow")
    T.falsy(DaylightUI.Motion.Shown(ns.window), "Daylight UI's bag stays shut")
    -- The fight ends with the game's bag open: it stays the player's until they close it.
    stub.LeaveCombat(); stub.RunTimers()
    T.truthy(ContainerFrameCombinedBags:IsVisible(), "not pulled away from under the player")
    T.falsy(DaylightUI.Motion.Shown(ns.window))
    wheel()
    T.falsy(ContainerFrameCombinedBags:IsShown(), "closed by the wheel")
    T.truthy(parkedGame(ns), "and parked again")
    wheel()
    T.truthy(DaylightUI.Motion.Shown(ns.window), "the next opening is Daylight UI's bag")
    T.falsy(ContainerFrameCombinedBags:IsVisible(), "the game's out of sight again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bags on a controller: Daylight UI's bag open as a fight starts stays until closed, then the wheel opens the game's", function()
    local ns = login({})
    local listed = padOn()
    stub.onReset[#stub.onReset + 1] = padOff
    local f = open(ns)
    T.truthy(DaylightUI.Motion.Shown(f))
    stub.EnterCombat()
    -- Brought into view from addon code, its OnShow would run as Daylight UI's.
    T.truthy(parkedGame(ns), "the open game bag isn't moved into view")
    T.truthy(DaylightUI.Motion.Shown(f), "Daylight UI's bag still open")
    wheel()
    T.falsy(DaylightUI.Motion.Shown(f), "the wheel closes it, in a fight too")
    T.falsy(parkedGame(ns), "and the game's closed bag is lent now")
    wheel()
    T.truthy(listed[ContainerFrameCombinedBags], "the next press opens the game's, with the D-pad")
    T.falsy(DaylightUI.Motion.Shown(f))
    wheel()
    stub.LeaveCombat(); stub.RunTimers()
    T.truthy(parkedGame(ns), "closed in the fight: parked once it's over")
    wheel()
    T.truthy(DaylightUI.Motion.Shown(f), "Daylight UI's bag again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bags with a mouse: a fight changes nothing", function()
    local ns = login({})
    stub.EnterCombat()
    T.truthy(parkedGame(ns), "the game's bag stays parked")
    wheel()
    T.truthy(DaylightUI.Motion.Shown(ns.window), "Daylight UI's bag opens")
    T.falsy(ContainerFrameCombinedBags:IsVisible())
    wheel()
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ---------------------------------------------------------------------
-- The pointer over a bag slot. The game's tooltip refreshes its owner every
-- TOOLTIP_UPDATE_TIME (GameTooltip.lua: GameTooltip_IsUpdateNeeded, then
-- owner:UpdateTooltip()), and the slot's refresh (ContainerFrameItemButtonMixin:OnUpdate)
-- sets the pointer again: the plain one here, as the slot's hasItem stays the game's.
-- Daylight UI puts its magnifier back after that refresh only, never each frame.
-- ---------------------------------------------------------------------
T.test("bags: the try-on pointer follows Ctrl at once and the game's refresh, with no work on the frames between", function()
    local ns = login()
    open(ns)
    ns.FillAll(); stub.RunTimers()
    local ctrl, shown, reset = false, 0, 0
    _G.TOOLTIP_UPDATE_TIME = 0.2
    _G.IsModifiedClick = function(k) return k == "DRESSUP" and ctrl end
    _G.CanSellItems = function() return false end
    _G.SpellIsTargeting = function() return false end
    _G.ShowInspectCursor = function() shown = shown + 1 end
    local owner
    function GameTooltip:GetOwner() return owner end
    -- The game's own tooltip update, before Daylight UI hooks it.
    GameTooltip.updateTooltipTimer = TOOLTIP_UPDATE_TIME
    GameTooltip:SetScript("OnUpdate", function(self, elapsed)
        self.updateTooltipTimer = self.updateTooltipTimer - elapsed
        if self.updateTooltipTimer > 0 then return end
        self.updateTooltipTimer = TOOLTIP_UPDATE_TIME
        reset = reset + 1   -- the slot's refresh: the plain pointer
    end)
    GameTooltip:Show()
    local b = ns.Bags.Button(0, 1)
    owner = b
    b:GetScript("OnEnter")(b)
    T.eq(shown, 0, "no magnifier for a plain item without Ctrl")
    ctrl = true
    stub.FireEvent("MODIFIER_STATE_CHANGED", "LCTRL", 1)
    T.eq(shown, 1, "Ctrl pressed mid-hover: the try-on magnifier at once")
    -- One second at 60 fps: the magnifier goes back on after each of the game's
    -- 5 refreshes, and nothing runs for it on the frames between.
    shown = 0
    local onUpdate = GameTooltip:GetScript("OnUpdate")
    for _ = 1, 60 do onUpdate(GameTooltip, 1 / 60) end
    T.truthy(reset >= 4 and reset <= 6, "the game refreshed about five times: " .. reset)
    T.eq(shown, reset, "the magnifier went back on after each refresh, and only then")
    -- Hovering something else: nothing at all.
    owner = UIParent
    shown = 0
    for _ = 1, 60 do onUpdate(GameTooltip, 1 / 60) end
    T.eq(shown, 0, "another owner: left alone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
