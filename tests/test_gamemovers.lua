local stub = require("stub")

-- The game's own pop-ups: a proxy handle each, held at the moved spot.

local function load()
    local DUI = stub.Load({ before = function()
        -- In the game's bottom column, which lays it out from protected code.
        local bottom = CreateFrame("Frame", "BottomManagedFrameContainer", UIParent)
        local f = CreateFrame("Frame", "GroupLootContainer", UIParent)
        f.isManagedFrame, f.layoutParent = true, bottom
    end })
    stub.RunTimers()
    return DUI
end

T.test("game frames: one that exists gets a proxy mover; one that doesn't is skipped", function()
    local DUI = load()
    local e = DUI.Movers.Get("game.GroupLootContainer")
    T.truthy(e and e.proxy)
    T.isnil(DUI.Movers.Get("game.TicketStatusFrame"), "not on this client")
end)

T.test("game frames: untouched until moved, then held there when the game places it", function()
    local DUI = load()
    local f = _G.GroupLootContainer
    f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -10)
    T.eq((f:GetPoint(1)), "TOPLEFT", "the game's own spot kept")
    DUI.DB.Positions()["game.GroupLootContainer"] = { 50, 60 }
    DUI.Movers.Get("game.GroupLootContainer").onMoved("game.GroupLootContainer")
    local p, rel, _, x, y = f:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(x, 50); T.eq(y, 60)
    T.eq(f:GetParent(), UIParent, "out of the game's column, so its layouts skip it")
    -- No hook on its SetPoint. The game's column calls that from protected code,
    -- and with a hook on it the call fails ("attempt to call a nil value").
    T.isnil(rawget(f, "SetPoint"), "no hook on its SetPoint")
    -- Shown, the game takes it back into its column and lays it out.
    f:Hide()
    f:SetParent(BottomManagedFrameContainer)
    f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -10)
    f:Show()
    stub.RunTimers()
    T.eq((f:GetPoint(1)), "CENTER", "put back the frame after the game places it")
    T.eq(f:GetParent(), UIParent)
    DUI.Movers.Reset("game.GroupLootContainer")
    f:Hide(); f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -10); f:Show()
    stub.RunTimers()
    T.eq((f:GetPoint(1)), "TOPLEFT", "after a reset, the game's spot again")
end)

T.test("game frames: a reset while it's out puts it back in the game's column, where the game had it", function()
    local DUI = load()
    local f = _G.GroupLootContainer
    f:SetParent(BottomManagedFrameContainer)
    f:ClearAllPoints(); f:SetPoint("BOTTOM", BottomManagedFrameContainer, "TOP", 0, 12)
    f:Show()
    DUI.DB.Positions()["game.GroupLootContainer"] = { 50, 60 }
    DUI.Movers.Get("game.GroupLootContainer").onMoved("game.GroupLootContainer")
    T.eq(f:GetParent(), UIParent)
    DUI.Movers.Reset("game.GroupLootContainer")
    T.eq(f:GetParent(), BottomManagedFrameContainer, "back in the game's column")
    local p, rel, rp, x, y = f:GetPoint(1)
    T.eq(p, "BOTTOM"); T.eq(rel, BottomManagedFrameContainer); T.eq(rp, "TOP"); T.eq(x, 0); T.eq(y, 12)
    T.eq(f:GetNumPoints(), 1)
end)

T.test("game frames: a reset puts a frame outside the column back on its own spot", function()
    local DUI = stub.Load({ before = function()
        local e = CreateFrame("Frame", "UIErrorsFrame", UIParent)
        e:SetPoint("TOP", UIParent, "TOP", 0, -122)
    end })
    stub.RunTimers()
    DUI.DB.Positions()["game.UIErrorsFrame"] = { 0, 200 }
    DUI.Movers.Get("game.UIErrorsFrame").onMoved("game.UIErrorsFrame")
    T.eq((UIErrorsFrame:GetPoint(1)), "CENTER")
    DUI.Movers.Reset("game.UIErrorsFrame")
    local p, rel, rp, x, y = UIErrorsFrame:GetPoint(1)
    T.eq(p, "TOP"); T.eq(rel, UIParent); T.eq(rp, "TOP"); T.eq(x, 0); T.eq(y, -122)
end)

-- Every loading screen, Edit Mode change and toast showing places the moved
-- frames again. One the game didn't touch is already there and isn't written.
T.test("game frames: a moved frame already on its spot isn't placed again", function()
    local DUI = stub.Load({ before = function()
        CreateFrame("Frame", "UIErrorsFrame", UIParent):SetPoint("TOP", UIParent, "TOP", 0, -122)
        local c = CreateFrame("Frame", "ChatAlertFrame", UIParent)
        c:SetSize(30, 10)
        c:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 40, 300)
    end })
    stub.RunTimers()
    local e, c = _G.UIErrorsFrame, _G.ChatAlertFrame
    DUI.DB.Positions()["game.UIErrorsFrame"] = { 0, 200 }
    DUI.DB.Positions()["game.ChatAlertFrame"] = { 300, -100 }
    DUI.Movers.Get("game.UIErrorsFrame").onMoved("game.UIErrorsFrame")
    DUI.Movers.Get("game.ChatAlertFrame").onMoved("game.ChatAlertFrame")
    local writes = 0
    for _, f in ipairs({ e, c }) do
        for _, m in ipairs({ "ClearAllPoints", "SetPoint", "SetParent", "SetSize" }) do
            local real = f[m]
            rawset(f, m, function(...) writes = writes + 1; return real(...) end)
        end
    end
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    stub.FireEvent("EDIT_MODE_LAYOUTS_UPDATED")
    e:Hide(); e:Show()
    stub.RunTimers()
    T.eq(writes, 0, "nothing changed, nothing written")
    -- The game puts one back on its own spot: it's held at the moved one again.
    for _, m in ipairs({ "ClearAllPoints", "SetPoint", "SetParent", "SetSize" }) do rawset(e, m, nil); rawset(c, m, nil) end
    e:ClearAllPoints(); e:SetPoint("TOP", UIParent, "TOP", 0, -122)
    c:SetSize(30, 10)
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    stub.RunTimers()
    local p, rel, _, x, y = e:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(x, 0); T.eq(y, 200)
    T.eq(c:GetWidth(), 250, "a fit frame's size put back too")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("game frames: a damaged saved spot is ignored, the frame keeps the game's", function()
    local DUI = load()
    local f = _G.GroupLootContainer
    f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -10)
    DUI.DB.Positions()["game.GroupLootContainer"] = { "x", 0 / 0 }
    T.truthy(pcall(DUI.Movers.Get("game.GroupLootContainer").onMoved, "game.GroupLootContainer"))
    T.eq((f:GetPoint(1)), "TOPLEFT", "untouched")
end)

-- Battle.net toasts hang off the game's ChatAlertFrame by a corner
-- (AlertContainerMixin, justification LEFT unless the chat's buttons are on the
-- right), never from its center. Once moved it takes a toast's size, so the toast
-- fills the handle, and its handle starts where a toast will show.
local function toastWorld(justify)
    local DUI = stub.Load({ before = function()
        local f = CreateFrame("Frame", "ChatAlertFrame", UIParent)
        f:SetSize(30, 10)
        f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 40, 300)
        f.__center = { 55, 305 }
        f.GetJustification = function() return justify or "LEFT" end
    end })
    stub.RunTimers()
    return DUI, _G.ChatAlertFrame, DUI.Movers.Get("game.ChatAlertFrame")
end

T.test("battle.net logins: a handle standing where the toast shows, and the frame untouched until moved", function()
    local _, f, e = toastWorld()
    T.truthy(e and e.proxy, "a proxy handle")
    T.eq(e.label, "Battle.net Logins")
    T.eq((f:GetPoint(1)), "BOTTOMLEFT", "untouched")
    T.eq(f:GetWidth(), 30)
    local x, y = e.home()
    T.eq(x, 55 - UIParent:GetWidth() / 2 + 110, "its left edge on the frame's: the toast grows right from there")
    T.eq(y, 305 - UIParent:GetHeight() / 2 + 20, "and up from its bottom")
end)

T.test("battle.net logins: with the chat's buttons on the right the toast hangs from the right edge", function()
    local _, _, e = toastWorld("RIGHT")
    T.eq((e.home()), 55 - UIParent:GetWidth() / 2 - 110)
end)

T.test("battle.net logins: moved, it's a toast's size on the spot; a reset gives back the game's size and spot", function()
    local DUI, f, e = toastWorld()
    DUI.DB.Positions()["game.ChatAlertFrame"] = { 300, -100 }
    e.onMoved("game.ChatAlertFrame")
    local p, rel, _, x, y = f:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(x, 300); T.eq(y, -100)
    T.eq(f:GetWidth(), 250); T.eq(f:GetHeight(), 50)
    DUI.Movers.Reset("game.ChatAlertFrame")
    T.eq((f:GetPoint(1)), "BOTTOMLEFT")
    T.eq(f:GetWidth(), 30); T.eq(f:GetHeight(), 10)
end)

-- ChatAlertFrameMixin hangs the frame on the chat's side buttons, left of the
-- chat, and the countdown to a world refresh stands 30 right of its left edge
-- (SocialToast.lua). With the chat panel in the screen's corner the buttons are
-- past the left edge, and the countdown was cut off with them.
T.test("world refresh countdown: whole on screen with the chat panel in the corner", function()
    local DUI = stub.Load({ before = function()
        local chat = CreateFrame("Frame", "ChatFrame1", UIParent)
        chat:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 19, 20)
        local buttons = CreateFrame("Frame", "ChatFrame1ButtonFrame", chat)
        buttons:SetPoint("TOPRIGHT", chat, "TOPLEFT", -90, 0)
        local f = CreateFrame("Frame", "ChatAlertFrame", UIParent)
        f:SetSize(29, 10)
        f:SetPoint("BOTTOMLEFT", buttons, "TOPLEFT", 0, 27)
        f.__center = { -56.5, 182 }
    end })
    stub.RunTimers()
    local f = _G.ChatAlertFrame
    T.truthy(f:IsClampedToScreen(), "the client keeps what the countdown hangs from on the screen")
    local p, rel, rp, x, y = f:GetPoint(1)
    T.eq(p, "BOTTOMLEFT"); T.eq(rel, _G.ChatFrame1ButtonFrame, "still where the game hangs it")
    T.eq(rp, "TOPLEFT"); T.eq(x, 0); T.eq(y, 27)
    T.eq(f:GetNumPoints(), 1)
    DUI.DB.Positions()["game.ChatAlertFrame"] = { 300, -100 }
    DUI.Movers.Get("game.ChatAlertFrame").onMoved("game.ChatAlertFrame")
    DUI.Movers.Reset("game.ChatAlertFrame")
    T.truthy(f:IsClampedToScreen(), "and after its handle was moved and reset")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The loot window is an Edit Mode piece on this client, and addon code never moves
-- it because that taints it. Its spot goes into this profile's Edit Mode layout when
-- unlock mode ends, and the game places it there after the reload.
local function lootWorld(opts)
    opts = opts or {}
    local layouts = {}
    local DUI = stub.Load({ game = opts.game, before = function()
        Enum.EditModeSystem = { ActionBar = 0, LootFrame = 10, LossOfControl = 28, TimerBars = 17, ExtraAbilities = 5 }
        Enum.EditModeLossOfControlSetting = { Size = 0 }
        Enum.EditModeTimerBarsSetting = { Size = 0 }
        Enum.EditModeLayoutType = { Preset = 0, Account = 1 }
        _G.CopyTable = function(t)
            local c = {}
            for k, v in pairs(t) do c[k] = type(v) == "table" and CopyTable(v) or v end
            return c
        end
        local function loot(x)
            return { system = 10, isInDefaultPosition = x == nil, settings = {},
                     anchorInfo = { point = "LEFT", relativeTo = "UIParent", relativePoint = "LEFT", offsetX = x or 16, offsetY = 116 } }
        end
        -- The game's Modern preset: the middle of the screen.
        local function cc()
            return { system = 28, isInDefaultPosition = true, settings = {},
                     anchorInfo = { point = "CENTER", relativeTo = "UIParent", relativePoint = "CENTER", offsetX = 0, offsetY = 0 } }
        end
        -- The Timer Bars piece (the breath bar): hangs from the top, 100 down.
        local function timers()
            return { system = 17, isInDefaultPosition = true, settings = {},
                     anchorInfo = { point = "TOP", relativeTo = "UIParent", relativePoint = "TOP", offsetX = 0, offsetY = -100 } }
        end
        -- The extra action button's holder, stacked with the game's bottom bars.
        local function extra()
            return { system = 5, isInDefaultPosition = true, settings = {},
                     anchorInfo = { point = "BOTTOM", relativeTo = "UIParent", relativePoint = "BOTTOM", offsetX = 0, offsetY = 45 } }
        end
        _G.EditModePresetLayoutManager = { GetCopyOfPresetLayouts = function()
            return { { layoutIndex = 1, layoutType = 0, layoutName = "Modern", systems = { loot(), cc(), timers(), extra() } } }
        end }
        layouts.list = { { layoutType = 1, layoutName = opts.layoutName or "DaylightUI - DPS/Tank", systems = { loot(opts.movedInEditMode), cc(), timers(), extra() } } }
        layouts.active = 2
        _G.C_EditMode = {
            GetLayouts = function() return { layouts = CopyTable(layouts.list), activeLayout = layouts.active } end,
            SaveLayouts = function(info)
                layouts.list = {}
                for _, l in ipairs(info.layouts) do if l.layoutType ~= 0 then layouts.list[#layouts.list + 1] = l end end
                layouts.saves = (layouts.saves or 0) + 1
            end,
            SetActiveLayout = function(i) layouts.active = i end,
        }
        _G.EditModeManagerFrame = CreateFrame("Frame", "EditModeManagerFrame", UIParent)
        EditModeManagerFrame.accountSettings = {}
        EditModeManagerFrame:Hide()
        _G.GetCVarBool = function(name) return opts.underMouse == true and name == "lootUnderMouse" end
        -- A player who has seen the setup guide (it holds reload prompts while open).
        DaylightUIDB = { installerSeen = 1e9 }
        local f = CreateFrame("Frame", "LootFrame", UIParent)
        f:SetSize(260, 400)
        f:SetPoint("LEFT", UIParent, "LEFT", 16, 116)
        f:Hide()
        local c = CreateFrame("Frame", "LossOfControlFrame", UIParent)
        c:SetSize(256, 58)
        c:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        c:Hide()
        -- The game's EditModeSystemMixin.
        c.editSize = opts.ccSize or 100
        c.GetSettingValue = function(self, setting)
            return setting == Enum.EditModeLossOfControlSetting.Size and self.editSize or 0
        end
        -- The breath bar's container: empty and hidden until a timer runs, so it has no size.
        local t = CreateFrame("Frame", "MirrorTimerContainer", UIParent)
        t:SetPoint("TOP", UIParent, "TOP", 0, -100)
        t:Hide()
        -- ExtraAbilityContainer.xml and ExtraActionBar.xml: a 52 button in the middle
        -- of a 256x128 frame that takes the mouse, protected by the button in it.
        local box = CreateFrame("Frame", "ExtraAbilityContainer", UIParent)
        box:SetSize(250, 120)
        box:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        box.systemInfo = { isInDefaultPosition = true }
        -- EditModeSystemTemplates.lua swaps these methods for its own, which write into
        -- Edit Mode's tables. Only the plain ones are safe for an addon, out of combat.
        for _, m in ipairs({ "SetPoint", "ClearAllPoints" }) do
            local plain = box[m]
            box[m .. "Base"] = function(...)
                if InCombatLockdown() then error("blocked: " .. m .. " in combat") end
                return plain(...)
            end
            box[m] = function() error("tainted Edit Mode: " .. m) end
        end
        box:Hide()
        local bar = CreateFrame("Frame", "ExtraActionBarFrame", box)
        bar:SetSize(256, 128)
        bar:EnableMouse(true)
        bar.IsProtected = function() return true end
        local set = bar.EnableMouse
        bar.EnableMouse = function(self, on)
            if InCombatLockdown() then error("blocked: EnableMouse in combat") end
            return set(self, on)
        end
        bar.button = CreateFrame("CheckButton", "ExtraActionButton1", bar)
        bar.button:SetSize(52, 52)
        bar.button:EnableMouse(true)
        if opts.fight then stub.combat = true end
        if opts.db then opts.db(DaylightUIDB) end
    end })
    stub.RunTimers()
    return DUI, layouts
end

local function lootEntry(layouts) return layouts.list[1].systems[1] end
local function ccEntry(layouts) return layouts.list[1].systems[2] end
local function timersEntry(layouts) return layouts.list[1].systems[3] end

T.test("loot window: a handle that never moves the frame; locking writes the spot into our layout and asks for a reload", function()
    local DUI, layouts = lootWorld()
    local e = DUI.Movers.Get("game.LootFrame")
    T.truthy(e and e.proxy, "a proxy handle")
    T.isnil(rawget(LootFrame, "SetPoint"), "no hook on its SetPoint")
    DUI.Movers.Unlock()
    DUI.Movers.Lock()
    T.isnil(layouts.saves, "nothing moved: nothing written")
    T.isnil(stub.Asked(), "and no reload asked")

    DUI.Movers.Unlock()
    DUI.DB.Positions()["game.LootFrame"] = { -300, 120 }
    e.onMoved("game.LootFrame")
    T.eq((LootFrame:GetPoint(1)), "LEFT", "the frame itself stays where the game put it")
    DUI.Movers.Lock()
    T.eq(layouts.saves, 1, "written once, on lock")
    local a = lootEntry(layouts).anchorInfo
    T.eq(a.point, "CENTER"); T.eq(a.relativeTo, "UIParent"); T.eq(a.relativePoint, "CENTER")
    T.eq(a.offsetX, -300); T.eq(a.offsetY, 120)
    T.eq(lootEntry(layouts).isInDefaultPosition, false)
    T.eq(stub.Asked(), "reload", "asks for the reload that puts it there")
    T.eq((LootFrame:GetPoint(1)), "LEFT", "still never moved by us")
end)

T.test("loot window: a reset puts the game's own spot back in the layout", function()
    local DUI, layouts = lootWorld({ movedInEditMode = 400 })
    DUI.Movers.Unlock()
    DUI.Movers.Reset("game.LootFrame")
    DUI.Movers.Lock()
    T.eq(layouts.saves, 1)
    local entry = lootEntry(layouts)
    T.eq(entry.isInDefaultPosition, true)
    T.eq(entry.anchorInfo.point, "LEFT"); T.eq(entry.anchorInfo.offsetX, 16, "the preset's spot")
end)

T.test("loot window: on an Edit Mode layout of the player's own, a move goes into that layout", function()
    local DUI, layouts = lootWorld({ layoutName = "My Layout" })
    -- A set-up character: no setup guide open to hold the reload question back.
    DUI.InstallerUI.IsShown = function() return false end
    DUI.Movers.Unlock()
    DUI.Movers.Lock()
    T.isnil(layouts.saves, "nothing moved: nothing written")
    DUI.Movers.Unlock()
    DUI.DB.Positions()["game.LootFrame"] = { -300, 120 }
    DUI.Movers.Get("game.LootFrame").onMoved("game.LootFrame")
    DUI.Movers.Lock()
    T.eq(layouts.saves, 1, "written once")
    T.eq(#layouts.list, 1, "no layout added"); T.eq(layouts.active, 2, "still on it")
    T.eq(layouts.list[1].layoutName, "My Layout")
    local a = lootEntry(layouts).anchorInfo
    T.eq(a.point, "CENTER"); T.eq(a.offsetX, -300); T.eq(a.offsetY, 120)
    T.eq(lootEntry(layouts).isInDefaultPosition, false)
    T.eq(ccEntry(layouts).isInDefaultPosition, true, "only the piece that was moved")
    T.eq(stub.Asked(), "reload")
    -- Reset: the piece Daylight UI placed goes back to the game's spot.
    DUI.Movers.Unlock()
    DUI.Movers.Reset("game.LootFrame")
    DUI.Movers.Lock()
    T.eq(lootEntry(layouts).isInDefaultPosition, true)
end)

T.test("loot window: a handle dragged before, that this layout never got, is written at the next lock", function()
    local DUI, layouts = lootWorld({ layoutName = "My Layout" })
    DUI.InstallerUI.IsShown = function() return false end
    DUI.DB.Positions()["game.LootFrame"] = { -300, 120 }
    DUI.Movers.Unlock()
    DUI.Movers.Lock()
    T.eq(layouts.saves, 1, "written without dragging it again")
    T.eq(lootEntry(layouts).anchorInfo.offsetX, -300)
    T.eq(ccEntry(layouts).isInDefaultPosition, true, "a piece with no saved spot stays")
    T.eq(stub.Asked(), "reload")
    DUI.Movers.Unlock()
    DUI.Movers.Lock()
    T.eq(layouts.saves, 1, "once is enough")
end)

T.test("loot window: a piece the player put somewhere in the game's Edit Mode isn't taken to an old handle spot", function()
    local DUI, layouts = lootWorld({ layoutName = "My Layout", movedInEditMode = 400 })
    DUI.DB.Positions()["game.LootFrame"] = { -300, 120 }
    DUI.Movers.Unlock()
    DUI.Movers.Lock()
    T.isnil(layouts.saves)
    T.eq(lootEntry(layouts).anchorInfo.offsetX, 400)
end)

for _, name in ipairs({ "My Layout", "DaylightUI - DPS/Tank" }) do
    T.test("loot window: dragged, then a /reload with unlock mode still open, is written on the way out: " .. name, function()
        local DUI, layouts = lootWorld({ layoutName = name })
        DUI.Movers.Unlock()
        DUI.DB.Positions()["game.LootFrame"] = { -300, 120 }
        DUI.Movers.Get("game.LootFrame").onMoved("game.LootFrame")
        stub.FireEvent("PLAYER_LOGOUT")
        T.eq(layouts.saves, 1)
        T.eq(lootEntry(layouts).anchorInfo.offsetX, -300)
    end)
end

T.test("loot window: leaving the game with nothing dragged writes nothing", function()
    local DUI, layouts = lootWorld({ layoutName = "My Layout" })
    DUI.DB.Positions()["game.LootFrame"] = { -300, 120 }
    stub.FireEvent("PLAYER_LOGOUT")
    T.isnil(layouts.saves)
end)

T.test("loot window: a reset leaves a spot the player set in the game's Edit Mode on a layout of their own", function()
    local DUI, layouts = lootWorld({ layoutName = "My Layout", movedInEditMode = 400 })
    DUI.Movers.Unlock()
    DUI.Movers.ResetAll()
    DUI.Movers.Lock()
    T.isnil(layouts.saves)
    T.eq(lootEntry(layouts).anchorInfo.offsetX, 400)
end)

T.test("loot window: on one of the game's preset layouts there is nothing to write to, so chat says where to move it", function()
    local DUI, layouts = lootWorld({ layoutName = "My Layout" })
    layouts.active = 1
    DUI.Movers.Unlock()
    DUI.DB.Positions()["game.LootFrame"] = { -300, 120 }
    DUI.Movers.Get("game.LootFrame").onMoved("game.LootFrame")
    DUI.Movers.Lock()
    T.isnil(layouts.saves)
    T.truthy(stub.ChatContains("Edit Mode"), "told to move it in the game's Edit Mode")
end)

T.test("loot window: no handle while the game opens loot at the mouse", function()
    local DUI = lootWorld({ underMouse = true })
    local e = DUI.Movers.Get("game.LootFrame")
    T.truthy(e and e.active, "has an in-use check")
    T.falsy(e.active(), "the game's 'open loot window at mouse' decides the spot")
end)

T.test("cc alert: an unlock handle that never moves the frame; locking writes the spot and asks for the reload", function()
    local DUI, layouts = lootWorld()
    local e = DUI.Movers.Get("game.LossOfControlFrame")
    T.truthy(e and e.proxy, "a proxy handle")
    DUI.Movers.Unlock()
    DUI.DB.Positions()["game.LossOfControlFrame"] = { 40, -200 }
    e.onMoved("game.LossOfControlFrame")
    DUI.Movers.Lock()
    T.eq(layouts.saves, 1, "written once, on lock")
    local a = ccEntry(layouts).anchorInfo
    T.eq(a.point, "CENTER"); T.eq(a.offsetX, 40); T.eq(a.offsetY, -200)
    T.eq(ccEntry(layouts).isInDefaultPosition, false)
    T.eq(stub.Asked(), "reload")
    local p, _, _, x = LossOfControlFrame:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(x, 0, "never moved by us")
end)

T.test("cc alert: a reset puts the game's own spot back", function()
    local DUI, layouts = lootWorld()
    DUI.DB.Positions()["game.LossOfControlFrame"] = { 40, -200 }
    DUI.Movers.Unlock()
    DUI.Movers.Get("game.LossOfControlFrame").onMoved("game.LossOfControlFrame")
    DUI.Movers.Lock()
    DUI.Movers.Unlock()
    DUI.Movers.Reset("game.LossOfControlFrame")
    DUI.Movers.Lock()
    T.eq(ccEntry(layouts).isInDefaultPosition, true)
    T.eq(ccEntry(layouts).anchorInfo.offsetX, 0, "the preset's spot")
end)

T.test("cc alert: moved in a layout of the player's own as a fight starts, it is written once the fight ends", function()
    local DUI, layouts = lootWorld({ layoutName = "My Layout" })
    DUI.Movers.Unlock()
    DUI.DB.Positions()["game.LossOfControlFrame"] = { 40, -200 }
    DUI.Movers.Get("game.LossOfControlFrame").onMoved("game.LossOfControlFrame")
    stub.combat = true
    DUI.Movers.Lock()
    T.isnil(layouts.saves, "not in the fight")
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    stub.RunTimers()
    T.eq(layouts.saves, 1)
    T.eq(ccEntry(layouts).anchorInfo.offsetY, -200)
    T.eq(lootEntry(layouts).isInDefaultPosition, true)
end)

T.test("cc alert: moved with the loot window, one write and one reload question", function()
    local DUI, layouts = lootWorld()
    DUI.Movers.Unlock()
    DUI.DB.Positions()["game.LootFrame"] = { -300, 120 }
    DUI.DB.Positions()["game.LossOfControlFrame"] = { 40, -200 }
    DUI.Movers.Get("game.LootFrame").onMoved("game.LootFrame")
    DUI.Movers.Get("game.LossOfControlFrame").onMoved("game.LossOfControlFrame")
    DUI.Movers.Lock()
    T.eq(layouts.saves, 1)
    T.eq(lootEntry(layouts).anchorInfo.offsetX, -300)
    T.eq(ccEntry(layouts).anchorInfo.offsetX, 40)
end)

T.test("cc alert: its Edit Mode size stays, the master Scale goes on top, and survives the game setting it again", function()
    local DUI = lootWorld({ ccSize = 150 })
    LossOfControlFrame:SetScale(1.5)     -- the game's UpdateSystemSettingSize
    DUI.Movers.ApplyAll()
    T.near(LossOfControlFrame:GetScale(), 1.5, 1e-6, "at Scale 1, the player's own size kept")
    DUI.DB.General().scale = 0.8
    DUI.Movers.ApplyAll()
    T.near(LossOfControlFrame:GetScale(), 1.2, 1e-6)
    LossOfControlFrame:SetScale(1.5)     -- the game applies its layout again
    stub.FireEvent("EDIT_MODE_LAYOUTS_UPDATED")
    stub.RunTimers()
    T.near(LossOfControlFrame:GetScale(), 1.2, 1e-6)
end)

-- General Scale (Movers.Scale) reaches the game's pop-ups, which scale by their own
-- kind. The frames themselves hang from UIParent, not from the handle's frame
-- (GroupLootFrame1-4 in the XML, alerts from a pool made on UIParent), so scaling
-- the container alone would leave them full size.
local function popupWorld(scale)
    local DUI = stub.Load({ before = function()
        DaylightUIDB = { installerSeen = 1e9 }
        local bottom = CreateFrame("Frame", "BottomManagedFrameContainer", UIParent)
        local c = CreateFrame("Frame", "GroupLootContainer", UIParent)
        c.isManagedFrame, c.layoutParent = true, bottom
        for i = 1, 4 do CreateFrame("Frame", "GroupLootFrame" .. i, UIParent) end
        CreateFrame("Frame", "AlertFrame", UIParent)
        CreateFrame("Frame", "ChatAlertFrame", UIParent)
        CreateFrame("Frame", "UIErrorsFrame", UIParent)
        -- AlertFrames.lua: every toast comes through here (Battle.net's too).
        _G.AlertFrame_ShowNewAlert = function(f) f:Show() end
    end })
    stub.RunTimers()
    if scale then
        DUI.DB.General().scale = scale
        DUI.Fire("StyleChanged")
        stub.RunTimers()
    end
    return DUI
end

T.test("game frames: General Scale reaches the roll popups and their container", function()
    popupWorld(0.8)
    for i = 1, 4 do T.near(_G["GroupLootFrame" .. i]:GetScale(), 0.8, 1e-6, "roll " .. i) end
    T.near(GroupLootContainer:GetScale(), 0.8, 1e-6, "the stack's spacing comes with it")
end)

T.test("game frames: General Scale reaches every toast as it shows, not the anchor", function()
    popupWorld(0.8)
    local toast = CreateFrame("Frame", nil, UIParent)
    AlertFrame_ShowNewAlert(toast)
    T.near(toast:GetScale(), 0.8, 1e-6, "a loot won toast")
    T.near(AlertFrame:GetScale(), 1, 1e-6, "the anchor only holds the spot")
end)

T.test("game frames: a Battle.net toast follows its own handle's size", function()
    local DUI = popupWorld(0.8)
    DUI.Movers.SetPieceScale("game.ChatAlertFrame", 1.5)
    local toast = CreateFrame("Frame", nil, UIParent)
    toast.GetAlertContainer = function() return ChatAlertFrame end
    AlertFrame_ShowNewAlert(toast)
    T.near(toast:GetScale(), 1.2, 1e-6)
end)

T.test("game frames: at Scale 1 and never sized, nothing of the game's is written", function()
    popupWorld()
    local wrote = 0
    local real = GroupLootFrame1.SetScale
    GroupLootFrame1.SetScale = function(self, s) wrote = wrote + 1; real(self, s) end
    DaylightUI.Fire("StyleChanged")
    stub.RunTimers()
    T.eq(wrote, 0)
end)

T.test("game frames: a moved popup keeps its spot when the scale changes", function()
    local DUI = popupWorld()
    DUI.DB.Positions()["game.GroupLootContainer"] = { 80, 100 }
    DUI.Movers.Get("game.GroupLootContainer").onMoved("game.GroupLootContainer")
    DUI.DB.General().scale = 0.5
    DUI.Fire("StyleChanged")
    stub.RunTimers()
    local _, _, _, x, y = GroupLootContainer:GetPoint(1)
    T.near(x, 160, 1e-6, "in the frame's own units, so the same place on screen")
    T.near(y, 200, 1e-6)
end)

T.test("game frames: the wheel sizes a popup, a right-click puts it back on the master", function()
    local DUI = popupWorld(0.8)
    T.truthy(DUI.Movers.Scalable("game.GroupLootContainer"))
    DUI.Movers.SetPieceScale("game.GroupLootContainer", 1.5)
    T.near(GroupLootFrame2:GetScale(), 1.2, 1e-6, "master times its own")
    DUI.Movers.Reset("game.GroupLootContainer")
    T.near(GroupLootFrame2:GetScale(), 0.8, 1e-6)
end)

T.test("game frames: a handle is the size its popup draws at", function()
    local DUI = popupWorld(0.5)
    DUI.Movers.Unlock()
    local h = DUI.Movers.Handle("game.GroupLootContainer")
    T.near(h:GetWidth(), 150, 1e-6, "a roll card's 300 at half size")
    T.near(h:GetHeight(), 50, 1e-6)
    DUI.Movers.Lock()
end)

T.test("game frames: a scale change in a fight waits for its end", function()
    local DUI = popupWorld()
    stub.EnterCombat()
    DUI.DB.General().scale = 0.8
    DUI.Movers.ApplyAll()
    T.near(GroupLootFrame1:GetScale(), 1, 1e-6, "not in the fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.near(GroupLootFrame1:GetScale(), 0.8, 1e-6)
end)

T.test("loot window: follows General Scale, the Edit Mode spot left to the game", function()
    local DUI = lootWorld()
    local before = { LootFrame:GetPoint(1) }
    DUI.DB.General().scale = 0.8
    DUI.Fire("StyleChanged")
    stub.RunTimers()
    T.near(LootFrame:GetScale(), 0.8, 1e-6)
    local p, _, _, x = LootFrame:GetPoint(1)
    T.eq(p, before[1], "never moved by our code: that taints it")
    T.eq(x, before[4])
end)

T.test("breath bar: a handle at the game's default spot that never moves the container", function()
    local DUI = lootWorld()
    local e = DUI.Movers.Get("game.MirrorTimerContainer")
    T.truthy(e and e.proxy, "a proxy handle, not a SetPoint mover")
    T.isnil(rawget(MirrorTimerContainer, "SetPoint"), "no hook on its SetPoint")
    local x, y = e.home()
    T.eq(x, 0)
    T.eq(y, UIParent:GetHeight() / 2 - 100 - 15, "the top of the screen, 100 down, by the handle's top edge")
    DUI.Movers.Unlock()
    local _, _, _, hx, hy = DUI.Movers.Handle("game.MirrorTimerContainer"):GetPoint(1)
    T.eq(hx, x); T.eq(hy, y, "not stuck in the screen's corner")
    DUI.Movers.Lock()
    T.eq((MirrorTimerContainer:GetPoint(1)), "TOP")
end)

T.test("breath bar: locking writes its top edge into our layout and asks for a reload", function()
    local DUI, layouts = lootWorld()
    local e = DUI.Movers.Get("game.MirrorTimerContainer")
    DUI.Movers.Unlock()
    DUI.DB.Positions()["game.MirrorTimerContainer"] = { 60, 200 }
    e.onMoved("game.MirrorTimerContainer")
    DUI.Movers.Lock()
    T.eq(layouts.saves, 1, "written once, on lock")
    local a = timersEntry(layouts).anchorInfo
    T.eq(a.point, "TOP"); T.eq(a.relativePoint, "TOP"); T.eq(a.relativeTo, "UIParent")
    T.eq(a.offsetX, 60)
    T.eq(a.offsetY, 200 - UIParent:GetHeight() / 2 + 15, "from the top edge, not the middle")
    T.eq(timersEntry(layouts).isInDefaultPosition, false)
    T.eq(stub.Asked(), "reload")
    T.eq(select(5, MirrorTimerContainer:GetPoint(1)), -100, "never moved by us")
    -- Unchanged on the next lock: nothing to write again.
    local saves = layouts.saves
    DUI.Movers.Unlock(); DUI.Movers.Lock()
    T.eq(layouts.saves, saves)
end)

T.test("breath bar: a reset puts the game's own spot back; on a layout of the player's own a move is written too", function()
    local DUI, layouts = lootWorld()
    DUI.DB.Positions()["game.MirrorTimerContainer"] = { 60, 200 }
    DUI.Movers.Unlock()
    DUI.Movers.Get("game.MirrorTimerContainer").onMoved("game.MirrorTimerContainer")
    DUI.Movers.Lock()
    DUI.Movers.Unlock()
    DUI.Movers.Reset("game.MirrorTimerContainer")
    DUI.Movers.Lock()
    T.eq(timersEntry(layouts).isInDefaultPosition, true)
    T.eq(timersEntry(layouts).anchorInfo.offsetY, -100, "the preset's spot")

    local DUI2, layouts2 = lootWorld({ layoutName = "My Layout" })
    DUI2.Movers.Unlock()
    DUI2.DB.Positions()["game.MirrorTimerContainer"] = { 60, 200 }
    DUI2.Movers.Get("game.MirrorTimerContainer").onMoved("game.MirrorTimerContainer")
    DUI2.Movers.Lock()
    T.eq(layouts2.saves, 1)
    T.eq(timersEntry(layouts2).anchorInfo.point, "TOP"); T.eq(timersEntry(layouts2).anchorInfo.offsetX, 60)
end)

-- Controller mode: the game rolls in its own window, put on the left by the
-- game, where the party frames stand. No profile flag: the game's controller
-- mode alone turns it all on, in every profile.
local function padRolls(on)
    _G.GamepadMode = on and { FrameControlsManager = { shownFrames = {}, FrameShown = function() end, FrameHidden = function() end } } or nil
    _G.InputUtil = on and { IsGamepadUIEnabled = function() return true end } or nil
end

T.test("loot rolls: in controller mode the game's roll window stands on the Loot Rolls slot, over the unit frames", function()
    local DUI = stub.Load({ before = function()
        CreateFrame("Frame", "GroupLootContainer", UIParent)
        local w = CreateFrame("Frame", "GamepadGroupLootRollFrame", UIParent)
        w:SetSize(300, 345)
        w:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 38, -347)
        w:Hide()
    end })
    stub.RunTimers()
    local w = _G.GamepadGroupLootRollFrame
    DUI.DB.Positions()["game.GroupLootContainer"] = { 120, -80 }
    padRolls(true)
    w:Show()
    local p, rel, rp, x, y = w:GetPoint(1)
    local _, sy, _, h = DUI.GameMovers.RollSlot()
    T.eq(p, "BOTTOM"); T.eq(rel, UIParent); T.eq(rp, "CENTER")
    T.eq(x, 120, "under the handle")
    T.eq(y, sy - h / 2, "its bottom on the slot's")
    T.eq(w:GetFrameStrata(), "DIALOG", "drawn above the unit frames")
    DUI.DB.Positions()["game.GroupLootContainer"] = { -40, 10 }
    DUI.Fire("RollSlotMoved")
    T.eq(select(4, w:GetPoint(1)), -40, "follows the handle when it's moved")
    padRolls(false)
end)

T.test("loot rolls: in controller mode the roll window starts above the game's controller bars, until the slot is moved", function()
    local DUI = stub.Load({ before = function()
        CreateFrame("Frame", "GroupLootContainer", UIParent)
        local w = CreateFrame("Frame", "GamepadGroupLootRollFrame", UIParent)
        w:SetSize(300, 345)
        w:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 38, -347)
        w:Hide()
    end })
    stub.RunTimers()
    padRolls(true)
    -- The game's bars, 656 wide and 202 high across the bottom middle.
    local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
    local bars = CreateFrame("Frame", "GamepadMainActionBarFrame", UIParent)
    function bars:GetLeft() return uw / 2 - 328 end
    function bars:GetRight() return uw / 2 + 328 end
    function bars:GetBottom() return 0 end
    function bars:GetTop() return 202 end
    bars:Show()
    local w = _G.GamepadGroupLootRollFrame
    w:Show()
    local _, sy, _, h = DUI.GameMovers.RollSlot()
    T.truthy(sy - h / 2 < 202 - uh / 2, "the slot's own spot is on the bars")
    T.eq(select(5, w:GetPoint(1)), 202 - uh / 2 + DUI.Movers.PAD_GAP, "its bottom just above them")
    local _, hy = DUI.Movers.Get("game.GroupLootContainer").home()
    T.eq(hy - h / 2, 202 - uh / 2 + DUI.Movers.PAD_GAP, "the unlock-mode handle stands with it")
    DUI.DB.Positions()["game.GroupLootContainer"] = { 0, -uh / 2 + 100 }
    DUI.Fire("RollSlotMoved")
    T.eq(select(5, w:GetPoint(1)), -uh / 2 + 100 - h / 2, "a slot placed by hand is kept")
    T.eq(select(2, DUI.Movers.Get("game.GroupLootContainer").home()), -uh / 2 + 100, "and its handle")
    bars:Hide()
    padRolls(false)
end)

-- Off until picked, so nobody's loot window moves by itself.
T.test("loot window: in controller mode it can open in the upper middle, not at the hidden pointer over the bars", function()
    local DUI = lootWorld()
    local f = _G.LootFrame
    local uh = UIParent:GetHeight()
    -- What the game's Open does in controller mode: the window at the pointer, then Show.
    local function open()
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", nil, "BOTTOMLEFT", 600, 350)
        f:Show()
        stub.RunTimers()
    end
    padRolls(true)
    open()
    stub.FireEvent("LOOT_OPENED")
    stub.RunTimers()
    T.eq((f:GetPoint(1)), "TOPLEFT", "left where the game puts it until it's turned on")
    f:Hide()
    DUI:Set("general", "padLootHigh", true)
    stub.RunTimers()
    open()
    local p, rel, rp, x, y = f:GetPoint(1)
    T.eq(p, "TOP"); T.eq(rel, UIParent); T.eq(rp, "TOP"); T.eq(x, 0)
    T.eq(y, -uh * DUI.GameMovers.PAD_LOOT_TOP, "its top 30% down from the screen's top")
    -- Opened again while still shown: only the event comes.
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", nil, "BOTTOMLEFT", 600, 350)
    stub.FireEvent("LOOT_OPENED")
    stub.RunTimers()
    T.eq((f:GetPoint(1)), "TOP", "placed again")
    f:Hide()
    -- Where the Loot Window handle was moved wins.
    DUI.DB.Positions()["game.LootFrame"] = { -300, 120 }
    open()
    p, rel, rp, x, y = f:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(x, -300); T.eq(y, 120, "on the handle")
    f:Hide()
    DUI.DB.Positions()["game.LootFrame"] = nil
    -- Mouse and keyboard: the game's spot.
    padRolls(false)
    open()
    T.eq((f:GetPoint(1)), "TOPLEFT", "and with mouse and keyboard")
    f:Hide()
    padRolls(true)
    DUI:Set("general", "padLootHigh", false)
    stub.RunTimers()
    open()
    T.eq((f:GetPoint(1)), "TOPLEFT", "turned off again: the game's spot")
    f:Hide()
    padRolls(false)
end)

T.test("loot rolls: with mouse and keyboard the game's controller roll window is left alone", function()
    local DUI = stub.Load({ before = function()
        local w = CreateFrame("Frame", "GamepadGroupLootRollFrame", UIParent)
        w:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 38, -347)
        w:Hide()
    end })
    stub.RunTimers()
    local w = _G.GamepadGroupLootRollFrame
    w:Show()
    T.eq((w:GetPoint(1)), "TOPLEFT")
    T.isnil(DUI.Movers.Get("game.GamepadGroupLootRollFrame"), "no handle of its own: the Loot Rolls one moves it")
end)

-- Ticket 1358: in a dungeon the game's window, left on the left of the screen,
-- sat under Daylight UI's party frames (same strata, made later), so no roll showed.
T.test("loot rolls: in controller mode the game's roll window draws above the party frames and stays on screen, in every profile", function()
    local DUI = stub.Load({ before = function()
        CreateFrame("Frame", "GroupLootContainer", UIParent)
        local w = CreateFrame("Frame", "GamepadGroupLootRollFrame", UIParent)
        w:SetSize(300, 345)
        w:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 38, -347)
        w:Hide()
    end })
    stub.RunTimers()
    local w = _G.GamepadGroupLootRollFrame
    -- The slot moved up to the top: its bottom on the slot, it would grow past
    -- the screen's top edge.
    padRolls(true)
    DUI.DB.Positions()["game.GroupLootContainer"] = { 0, UIParent:GetHeight() / 2 - 60 }
    w:Show()
    T.eq((w:GetPoint(1)), "BOTTOM")
    T.truthy(w:IsClampedToScreen(), "kept on screen when it grows up from a high slot")
    T.eq(w:GetFrameStrata(), "DIALOG")
    w:Hide()
    DUI.DB.Positions()["game.GroupLootContainer"] = nil
    padRolls(false)
end)

T.test("loot rolls: with mouse and keyboard the game's controller roll window keeps its strata", function()
    stub.Load({ before = function()
        local w = CreateFrame("Frame", "GamepadGroupLootRollFrame", UIParent)
        w:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 38, -347)
        w:Hide()
    end })
    stub.RunTimers()
    local w = _G.GamepadGroupLootRollFrame
    w:Show()
    T.truthy(w:GetFrameStrata() ~= "DIALOG")
    T.falsy(w:IsClampedToScreen())
end)

-- Retail's extra action button. The game draws a 52 button in a 256x128 frame that
-- takes the mouse, so spells couldn't be dropped on the bars it covers.
local EXTRA = "game.ExtraAbilityContainer"
local function extraEntry(layouts) return layouts.list[1].systems[4] end

T.test("extra action button: only the button takes the mouse, not the empty space around it", function()
    lootWorld({ game = "retail" })
    T.falsy(ExtraActionBarFrame:IsMouseEnabled(), "clicks and dragged spells reach what is under it")
    T.truthy(ExtraActionButton1:IsMouseEnabled(), "the button itself still works")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("extra action button: a reload in a fight waits for its end to free the space", function()
    lootWorld({ game = "retail", fight = true })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(ExtraActionBarFrame:IsMouseEnabled(), "nothing done in the fight")
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    stub.RunTimers()
    T.falsy(ExtraActionBarFrame:IsMouseEnabled())
end)

T.test("extra action button: its handle writes the spot into our layout, and a reset takes Daylight UI's own spot", function()
    local DUI, layouts = lootWorld({ game = "retail" })
    local e = DUI.Movers.Get(EXTRA)
    T.truthy(e and e.proxy, "a handle that never moves the frame")
    DUI.GameMovers.SetEditHome("ExtraAbilityContainer", function() return "BOTTOM", "BOTTOM", 400, 200 end)
    DUI.Movers.Unlock()
    local _, _, _, _, hy = DUI.Movers.Handle(EXTRA):GetPoint(1)
    T.truthy(hy < 0, "low on the screen, not in the middle where the unplaced frame sits")
    DUI.DB.Positions()[EXTRA] = { -300, 120 }
    e.onMoved(EXTRA)
    DUI.Movers.Lock()
    local a = extraEntry(layouts).anchorInfo
    T.eq(a.point, "CENTER"); T.eq(a.offsetX, -300); T.eq(a.offsetY, 120)
    T.eq(extraEntry(layouts).isInDefaultPosition, false, "out of the game's bottom stack")
    T.eq(stub.Asked(), "reload")
    T.eq((ExtraAbilityContainer:GetPoint(1)), "CENTER", "never moved by us")
    T.eq(select(4, ExtraAbilityContainer:GetPoint(1)), 0)

    DUI.Movers.Unlock()
    DUI.Movers.Reset(EXTRA)
    DUI.Movers.Lock()
    a = extraEntry(layouts).anchorInfo
    T.eq(a.point, "BOTTOM"); T.eq(a.offsetX, 400); T.eq(a.offsetY, 200)
    local saves = layouts.saves
    T.truthy(DUI.GameMovers.EditCurrent(layouts.list[1]), "up to date after the reset")
    DUI.Movers.Unlock(); DUI.Movers.Lock()
    T.eq(layouts.saves, saves, "nothing more to write")
end)

-- The fake game doesn't measure: a frame hung from the screen's middle or bottom edge
-- tells its center from its own anchor.
local function measured(f)
    f.GetCenter = function(self)
        local point, _, _, x, y = self:GetPoint(1)
        local w, h = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
        if point == "CENTER" then return w + (x or 0), h + (y or 0) end
        if point == "BOTTOM" then return w + x, y + self:GetHeight() / 2 end
    end
end

-- Where the button stands, as offsets from the middle of the screen.
local function extraAt()
    local cx, cy = ExtraAbilityContainer:GetCenter()
    return math.floor(cx - UIParent:GetWidth() / 2 + 0.5), math.floor(cy - UIParent:GetHeight() / 2 + 0.5)
end

-- The button is up at Daylight UI's own spot beside the bars, as after a login.
local function extraUp(opts)
    opts = opts or {}
    opts.game = "retail"
    local DUI, layouts = lootWorld(opts)
    local box = ExtraAbilityContainer
    measured(box)
    box.systemInfo.isInDefaultPosition = false
    box:ClearAllPointsBase()
    box:SetPointBase("BOTTOM", UIParent, "BOTTOM", 400, 200)
    box:Show()
    DUI.GameMovers.SetEditHome("ExtraAbilityContainer", function() return "BOTTOM", "BOTTOM", 400, 200 end)
    return DUI, layouts
end

local function dragExtra(DUI, x, y, drop)
    local h = DUI.Movers.Handle(EXTRA)
    measured(h)
    h:GetScript("OnMouseDown")(h, "LeftButton")
    h:GetScript("OnDragStart")(h)
    h:ClearAllPoints()
    h:SetPoint("CENTER", UIParent, "CENTER", x, y)
    h:GetScript("OnUpdate")(h, 0.02)
    if drop then drop() end
    h:GetScript("OnDragStop")(h)
    stub.RunTimers()
end

T.test("extra action button: the button on screen moves with its handle, and a reset takes it back", function()
    local DUI, layouts = extraUp()
    DUI.DB.General().gridSnap, DUI.DB.General().magnet = false, false
    local hx, hy = extraAt()
    DUI.Movers.Unlock()
    local x, y = extraAt()
    T.eq(x, hx, "unlocking moves nothing"); T.eq(y, hy)
    dragExtra(DUI, -300, 120, function()
        local mx, my = extraAt()
        T.eq(mx, -300, "along during the drag"); T.eq(my, 120)
    end)
    x, y = extraAt()
    T.eq(x, -300, "and it stays where it was dropped"); T.eq(y, 120)
    DUI.Movers.Reset(EXTRA)
    x, y = extraAt()
    T.eq(x, hx, "back beside the bars"); T.eq(y, hy)
    local _, _, _, sx, sy = DUI.Movers.Handle(EXTRA):GetPoint(1)
    T.near(sx, hx, 1, "with its handle"); T.near(sy, hy, 1)
    dragExtra(DUI, -300, 120)
    DUI.Movers.Lock()
    stub.RunTimers()
    T.near(extraEntry(layouts).anchorInfo.offsetX, -300, 1, "saved as before")
    x, y = extraAt()
    T.eq(x, -300); T.eq(y, 120)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("extra action button: a spot from an earlier session resets on screen too", function()
    local DUI = extraUp()
    local hx, hy = extraAt()
    DUI.Movers.Unlock()
    dragExtra(DUI, -300, 120)
    DUI.Movers.Lock()
    stub.FireEvent("EDIT_MODE_LAYOUTS_UPDATED")
    stub.RunTimers()
    DUI.Movers.Unlock()
    DUI.Movers.Reset(EXTRA)
    local x, y = extraAt()
    T.eq(x, hx); T.eq(y, hy)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("extra action button: on a layout of the player's own a reset takes it back where it stood", function()
    local DUI, layouts = extraUp({ layoutName = "Mine" })
    local box = ExtraAbilityContainer
    box:ClearAllPointsBase()
    box:SetPointBase("CENTER", UIParent, "CENTER", 50, -90)
    DUI.Movers.Unlock()
    dragExtra(DUI, -300, 120)
    DUI.Movers.Reset(EXTRA)
    local x, y = extraAt()
    T.eq(x, 50, "not the bars' spot: nothing was saved yet"); T.eq(y, -90)
    DUI.Movers.Lock()
    T.isnil(layouts.saves, "nothing written")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("extra action button: a fight starting mid-drag drops it without touching the button in combat", function()
    local DUI = extraUp()
    DUI.Movers.Unlock()
    dragExtra(DUI, -300, 120, function() stub.combat = true end)
    DUI.Movers.Reset(EXTRA)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("extra action button: resetting everything leaves a button nobody moved where it is", function()
    local DUI = extraUp()
    DUI.Movers.ResetAll()
    T.eq((ExtraAbilityContainer:GetPoint(1)), "BOTTOM", "still on the game's own anchor")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("extra action button: nothing changes for a player who never moves it, at any Scale", function()
    local DUI, layouts = lootWorld({ game = "retail", db = function(db)
        db.profiles = { ["DPS/Tank"] = { general = { scale = 0.8 } } }
    end })
    DUI.DB.General().scale = 0.8
    DUI.Fire("StyleChanged")
    stub.RunTimers()
    T.eq(ExtraAbilityContainer:GetScale(), 1, "the size it had")
    DUI.Movers.Unlock(); DUI.Movers.Lock()
    T.isnil(layouts.saves, "nothing written")
    T.isnil(stub.Asked(), "nothing asked")
end)

T.test("extra action button: Forever has none, so no handle and nothing touched", function()
    local DUI = lootWorld({ game = "forever" })
    T.isnil(DUI.Movers.Get(EXTRA))
    T.truthy(ExtraActionBarFrame:IsMouseEnabled())
end)
