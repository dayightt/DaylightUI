local stub = require("stub")

-- What the skins ask the game again and again while a window is open, or each time
-- one opens. Each test counts it, and checks the window still looks right.

local function login(before, game)
    stub.Load({ skins = true, game = game, before = before })
    stub.RunTimers()
    return stub.skins
end

-- A window of twenty quiet page buttons. asked.n counts how often one is asked
-- whether it has the mouse.
local function quietWindow(Kit)
    local host = CreateFrame("Frame", nil, UIParent)
    local asked, buttons = { n = 0 }, {}
    for i = 1, 20 do
        local b = CreateFrame("Button", nil, host)
        b:SetSize(24, 24)
        Kit.PageButton(b, "left", host)
        b.IsMouseMotionFocus = function(self) asked.n = asked.n + 1; return self.__over == true end
        buttons[i] = b
    end
    return host, buttons, asked
end

local function edge(Kit, b) return Kit.ShellOf(b).opts.borderColor end

-- A frame no addon may touch: any read of it errors.
local function forbidden()
    return setmetatable({}, { __index = function() error("a forbidden frame was touched") end })
end

for _, game in ipairs({ "forever", "retail" }) do
    T.test("skins speed (" .. game .. "): only the button under the mouse is asked about it each frame", function()
        local Kit = login(nil, game == "retail" and "retail" or nil).Kit
        local host, buttons, asked = quietWindow(Kit)
        local real, foci = _G.GetMouseFoci, {}
        local calls = 0
        _G.GetMouseFoci = function() calls = calls + 1; return foci end
        local function tick() stub.RunOnUpdate(Kit.quietPoller, 0.016) end
        tick()
        asked.n, calls = 0, 0
        for _ = 1, 10 do tick() end
        T.eq(asked.n, 0, "the mouse is elsewhere: no button asked")
        T.eq(calls, 10, "the game asked once a frame")
        -- The game wiped this button's enter and leave, so only the frame's look sees it.
        local b, rest = buttons[7], edge(Kit, buttons[7])
        b.__over, foci = true, { forbidden(), b }
        tick()
        T.eq(edge(Kit, b), Kit.SELECTED, "lit the same frame")
        T.eq(edge(Kit, buttons[8]), rest, "its neighbor isn't")
        asked.n = 0
        for _ = 1, 10 do tick() end
        T.eq(asked.n, 10, "one button asked a frame")
        -- To the next one in one frame, then off, then closed while lit.
        local c = buttons[8]
        b.__over, c.__over, foci = nil, true, { c }
        tick()
        T.eq(edge(Kit, b), rest, "the first lets go"); T.eq(edge(Kit, c), Kit.SELECTED, "the next lights")
        c.__over, foci = nil, {}
        tick()
        T.eq(edge(Kit, c), rest, "off")
        c.__over, foci = true, { c }
        tick()
        host:Hide()
        T.eq(edge(Kit, c), rest, "closed: at rest")
        host:Show(); tick()
        T.eq(edge(Kit, c), Kit.SELECTED, "opened under the mouse: lit")
        _G.GetMouseFoci = real
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("skins speed: a button that is grayed out or pressed still shows it the same frame", function()
    local Kit = login().Kit
    local host, buttons = quietWindow(Kit)
    local real = _G.GetMouseFoci
    _G.GetMouseFoci = function() return {} end
    local function tick() stub.RunOnUpdate(Kit.quietPoller, 0.016) end
    tick()
    buttons[3]:Disable()
    tick()
    T.eq(edge(Kit, buttons[3]), Kit.DISABLED_BORDER, "grayed out")
    buttons[3]:Enable()
    tick()
    T.eq(edge(Kit, buttons[3]), Kit.CONTROL_BORDER, "and back")
    -- With no list from the game, each button is asked itself.
    _G.GetMouseFoci = nil
    buttons[4].__over = true
    tick()
    T.eq(edge(Kit, buttons[4]), Kit.SELECTED, "lit without the list")
    _G.GetMouseFoci = real
    host:Hide()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("skins speed: opening the world map reads no shape, and a piece the game adds late is dressed", function()
    local map
    local Kit = login(function()
        map = CreateFrame("Frame", "WorldMapFrame", UIParent)
        map:SetSize(700, 500)
        map:Hide()
    end).Kit
    local shapes, real = 0, Kit.Shape
    Kit.Shape = function(f) if f == map then shapes = shapes + 1 end; return real(f) end
    map:Show()
    -- Filled by the game right after opening.
    map.SidePanelToggle = CreateFrame("Frame", nil, map)
    map.SidePanelToggle.CloseButton = CreateFrame("Button", nil, map.SidePanelToggle)
    stub.RunTimers()
    T.eq(shapes, 0, "the map's pins never walked")
    T.truthy(Kit.ShellOf(map.SidePanelToggle.CloseButton), "dressed a frame later")
    map:Hide(); map:Show(); stub.RunTimers()
    T.eq(shapes, 0)
    Kit.Shape = real
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("skins speed: a panel opening looks up no window's scale at the normal size, and a new size still lands", function()
    local WS = login().WindowScale
    _G.UIPanelWindows = _G.UIPanelWindows or {}
    local f = CreateFrame("Frame", "DemoSpeedPanel", UIParent)
    f:SetSize(300, 300)
    _G.UIPanelWindows.DemoSpeedPanel = { area = "left" }
    -- Not a frame, so every scan looks at it again: counts the scans.
    local scans = 0
    _G.DemoSpeedNoFrame = setmetatable({}, { __index = function(_, k) if k == "EnableMouseWheel" then scans = scans + 1 end end })
    _G.UIPanelWindows.DemoSpeedNoFrame = { area = "left" }
    for i = 1, 4 do stub.FireEvent("ADDON_LOADED", "Blizzard_Demo" .. i) end
    stub.RunTimers()
    T.eq(scans, 1, "four addons at once, one scan")
    local looked, get = 0, DaylightUI.Movers.Get
    DaylightUI.Movers.Get = function(key, ...)
        if key == "game.DemoSpeedPanel" then looked = looked + 1 end
        return get(key, ...)
    end
    for _ = 1, 5 do WS.ApplyAll() end
    T.eq(looked, 0, "nothing to set: nothing looked up")
    local g = DaylightUI.DB.General()
    local was = g.scale
    g.scale = 1.2
    WS.ApplyAll()
    T.near(f:GetScale(), 1.2, 1e-6, "a bigger Daylight UI scale reaches it")
    g.scale = 1
    WS.ApplyAll()
    T.near(f:GetScale(), 1, 1e-6, "and back")
    DaylightUI:Get("Skins", "windowScales").DemoSpeedPanel = 0.8
    WS.ApplyAll()
    T.near(f:GetScale(), 0.8, 1e-6, "its own size too")
    DaylightUI.Movers.Get = get
    g.scale = was
    _G.UIPanelWindows.DemoSpeedPanel, _G.UIPanelWindows.DemoSpeedNoFrame, _G.DemoSpeedNoFrame = nil, nil, nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
