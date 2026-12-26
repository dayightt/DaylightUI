-- The joins the client only takes from the game's own code: random and rated queues. One
-- secure button (Win.Caster) lies over ours while the mouse is on it and clicks the game's
-- own buttons on its hidden PvP page, so the game's code makes the call from the player's
-- press. The same press loads that page's addon: loaded by an addon it would break.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local Win = DUI.Win
local Retail = DUI.Lfg.Retail

local Press = { TAB = "PVEFrameTab2", KEYS = "PVEFrameTab3", WINDOW = "LFDMicroButton" }
Retail.Press = Press

-- The game's buttons have no names of their own for a macro to click, so each gets a
-- secure one that clicks it.
local function step(i, target)
    if type(target) == "string" then return "/click " .. target end
    local name = "DaylightUILfgStep" .. i
    local b = _G[name]
    if not b then
        b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
        b:RegisterForClicks("AnyUp")
        b:SetAttribute("useOnKeyDown", false)
        b:SetAttribute("type", "click")
    end
    b:SetAttribute("clickbutton", target)
    return "/click " .. name
end

local caster
local function on(control) return caster ~= nil and caster.button ~= nil and caster.button.row == control end

local function forward(name)
    return function(control)
        local fn = control:GetScript(name)
        if fn then fn(control) end
    end
end

local function lay(control)
    if InCombatLockdown() then return end
    local way = control.pressWay and control.pressWay(control)
    local clicks = way and way.clicks
    if not clicks or #clicks == 0 then
        if on(control) then caster.Hide() end
        return
    end
    if not caster then
        caster = Win.Caster({ name = "DaylightUILfgPress", above = function() return Retail.frame end,
            enter = forward("OnEnter"), leave = forward("OnLeave"),
            pre = function(row, button) if row.pressing and row.pressing.pre and button == "LeftButton" then row.pressing.pre() end end,
            post = function(row, button)
                local now = row.pressing
                if button ~= "LeftButton" or not now then return end
                if now.once then caster.Hide() end
                if now.post then now.post() end
            end })
    end
    local lines = {}
    for i, target in ipairs(clicks) do lines[i] = step(i, target) end
    control.pressing = way
    local b = caster.Over(control, { type1 = "macro", macrotext1 = table.concat(lines, "\n") })
    if b and not caster.pressed then
        caster.pressed = true
        for _, script in ipairs({ "OnMouseDown", "OnMouseUp" }) do
            b:SetScript(script, function(self, button)
                local fn = self.row and self.row:GetScript(script)
                if fn then fn(self.row, button) end
            end)
        end
    end
end

-- way(control) at each hover: { clicks = the game's buttons in turn (a frame, or a name),
-- pre, post, once } or nil while a plain click will do.
function Press.On(control, way)
    if control.pressWay then control.pressWay = way return end
    control.pressWay = way
    control:HookScript("OnEnter", function(self) if not on(self) then lay(self) end end)
end

-- What the control does changed under a still mouse.
function Press.Again(control)
    if on(control) or control:IsVisible() and control:IsMouseOver() == true then lay(control) end
end
function Press.Off() if caster then caster.Hide() end end

function Press.Loaded() return _G.PVPUIFrame ~= nil end

-- The game's own PvP page as itself, for the one thing only its menu can do. This window
-- closes and lets go of the game's, which then opens from the same press.
function Press.GameWindow()
    local clicks = { Press.WINDOW, Press.TAB }
    if PVPQueueFrame and PVPQueueFrame.CategoryButton1 then clicks[3] = PVPQueueFrame.CategoryButton1 end
    return { clicks = clicks, once = true, pre = Retail.StepAside }
end

-- One of its battlegrounds in the game's own list, while that list is the one it shows.
local function listButton(id)
    local box = HonorFrame.SpecificScrollBox
    if type(box) ~= "table" or type(box.FindFrameByPredicate) ~= "function" then return nil end
    return box:FindFrameByPredicate(function(b) return b.bgID == id end)
end

-- Join alone once the game's page has the right pick and its Join is on: a join that comes
-- in the same press as its pick isn't always taken.
local function join(picked, mode, go)
    if picked == mode and go:IsEnabled() then return { go } end
    return { mode, go }
end

-- The clicks that join a mode of Quick Match, or nil when the game's page shows its other
-- list: Join then takes that list's pick, and only the game's menu switches it.
function Press.Quick(m)
    if not Press.Loaded() then return { Press.TAB } end
    local f = HonorFrame
    if not m.single then return f.type == "bonus" and join(f.BonusFrame.selectedButton, f.BonusFrame[m.press], f.QueueButton) or nil end
    if f.type ~= "specific" then return nil end
    if f.SpecificScrollBox.selectionID == m.id then return { f.QueueButton } end
    local b = listButton(m.id)
    return b and { b, f.QueueButton } or nil
end

function Press.Rated(m)
    if not Press.Loaded() then return { Press.TAB } end
    return join(ConquestFrame.selectedButton, ConquestFrame[m.press], ConquestFrame.JoinButton)
end

-- The Plunderstore, opened by the game's button for it: opened from here, the window
-- things are bought in would run as an addon's. after: once pressed.
function Press.Store(after)
    if not Press.Loaded() then return { clicks = { Press.TAB }, once = true, post = after } end
    local side = PVPQueueFrame.HonorInset
    local panel = side and side.PlunderstormPanel
    return panel and panel.PlunderstoreButton and { clicks = { panel.PlunderstoreButton } } or nil
end

-- The rail's PvP rows load the game's page the first time. Plunderstorm's picks that page
-- there as well until it isn't new any more: only then does the game take its own mark
-- off the micro menu.
local LOADS = { quick = true, rated = true, plunder = true }
function Press.Rail(row)
    Press.On(row, function(b)
        local id = b.spec and b.spec.id
        if id == "keys" and not b.spec.dim and not _G.ChallengesFrame then
            return { clicks = { Press.KEYS }, once = true, post = function() Retail.ShowPage(id, true) end }
        end
        if b.spec.dim or not LOADS[id] then return nil end
        local clicks = not Press.Loaded() and { Press.TAB } or nil
        if not clicks and id == "plunder" and Retail.Plunder.Marked() and PVPQueueFrame.CategoryButton5 then clicks = { PVPQueueFrame.CategoryButton5 } end
        return clicks and { clicks = clicks, once = true, post = function() Retail.ShowPage(id, true) end } or nil
    end)
end
