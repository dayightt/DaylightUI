-- The leader drawer: the tools the game's raid manager gives a group leader
-- (it's hidden along with the raid frames, see Blizzard.lua), restyled. A small
-- tab with a crown hugs the left screen edge (it has its own unlock handle,
-- and Shift-drag moves it anywhere). Clicking it sweeps a card out toward the
-- middle of the screen, like the minimap's addon drawer
-- (InfoPanel/Drawer.lua): ready check, role check, a pull timer, target
-- markers and world markers. The leader and raid assists see it while the
-- party or raid frames are up. With `leader.show` a party's tank, or anyone in
-- a party, sees it too: every member may mark, but ready check and pull stay
-- with the leader.
--
-- The markers are secure buttons (SecureActionButtonTemplate) so they work in
-- combat. That makes the card protected: it only sweeps and moves out of
-- combat, and combat starting mid-sweep finishes it instantly
-- (PLAYER_REGEN_DISABLED still allows that). In combat the tab's click shows
-- or hides the card from a secure snippet (Leader.TOGGLE), so a closed card
-- rests at its full size. Ready check, role check and the pull timer are game
-- calls that are blocked in combat and under the client's restrictions, so
-- they're plain buttons that dim then (the game's manager calls the same
-- functions from plain buttons).

local _, ns = ...
local DUI = DaylightUI
local Style, Motion, W = DUI.Style, DUI.Motion, DUI.Widgets
local L = DUI.L

local Leader = {}
ns.Leader = Leader

Leader.TAB = { 16, 44 }      -- the tab's width and height
Leader.CROWN = 12            -- the crown on it
Leader.SPACE = 6             -- gap between the tab and the card
Leader.MOVER = "unitframes.leader"
-- Hugs the left screen edge, halfway up (screen clamping keeps it flush).
Leader.HOME = { "LEFT", nil, "LEFT", 0, 0 }
Leader.WIDTH = 256           -- the card's width when open
Leader.PAD = 12              -- padding inside the card
Leader.GAP = 6               -- gap between buttons
Leader.SECTION_GAP = 12      -- gap between sections
Leader.TITLE_GAP = 6         -- gap from a section's title to its buttons
Leader.BUTTON_H = 24
Leader.MARK = 22             -- a marker square
Leader.MARK_GAP = 4
Leader.CLEAR_GAP = 8         -- the clear square sits a little further off
Leader.BORDER = 2
-- Slim: no section titles and rows closer together, about half the height.
-- The chevron in the card's top right switches it (`leader.slim`).
Leader.SLIM_GAP = 6
Leader.SLIM_BUTTON = 20      -- the chevron's hit box (W.IconButton)
Leader.SLIM_INSET = 3        -- its 14 px icon lines up with the card's padding
Leader.PULLS = { 5, 10, 15 } -- the pull timer's seconds
-- The rows ripple in like the map drawer's icons: the first this long after
-- the card, each next one this much later, rising this far.
Leader.LEAD, Leader.STAGGER, Leader.RISE = 0.03, 0.03, 4
-- Both marker rows run skull first, like the game's manager. Target markers
-- use their own number. World marker n uses target icon WORLD_ICON[n]
-- (1 square, 2 triangle, 3 diamond, 4 cross, 5 star, 6 circle, 7 moon,
-- 8 skull; the game's WORLD_RAID_MARKER_ORDER).
Leader.TARGET_ORDER = { 8, 7, 6, 5, 4, 3, 2, 1 }
Leader.WORLD_ORDER = { 8, 4, 1, 7, 2, 3, 6, 5 }
Leader.WORLD_ICON = { 6, 4, 3, 7, 1, 2, 5, 8 }
Leader.ICON = DUI.MEDIA .. "marker-%d.png"
Leader.CLEAR_ICON = DUI.MEDIA .. "marker-clear.png"
-- World markers wear a small beacon, like the light they leave on the ground: a
-- glow pool at the button's foot and a faint column rising from it, in the
-- marker's color (by target icon number). It tells the two rows apart without
-- titles, so the slim card reads too.
Leader.BEACON = {
    { 1, 0.86, 0.3 },    -- star
    { 1, 0.6, 0.25 },    -- circle
    { 0.8, 0.5, 0.95 },  -- diamond
    { 0.4, 0.85, 0.35 }, -- triangle
    { 0.8, 0.85, 0.95 }, -- moon
    { 0.3, 0.65, 1 },    -- square
    { 1, 0.35, 0.3 },    -- cross
    { 0.95, 0.93, 0.9 }, -- skull
}
Leader.POOL = DUI.MEDIA .. "glow.png"
Leader.BEAM = DUI.MEDIA .. "waypoint-beam.png"
Leader.POOL_H = 9            -- the glow pool's height
Leader.POOL_ALPHA = 0.85     -- at rest; hover lights it fully
Leader.BEAM_W = 14
Leader.BEAM_ALPHA = 0.5
Leader.LIFT = 3              -- the icon shrinks this much and stands on the pool
-- Our own flat icons for Ready (the tick, in the accent) and Role (the three
-- role badges the group frames use), so no language can break them.
Leader.READY_ICON = DUI.MEDIA .. "ui-check.png"
function Leader.RoleIcons()
    local UF = ns.UF
    local out = {}
    for _, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
        local c = UF.ROLE_COORDS[role]
        out[#out + 1] = { UF.ROLE_ICON_TEXTURE, c[1], c[2], c[3], c[4] }
    end
    return out
end

local tab, card, clip, inner, driver, slimButton, morpher
local sections = {}          -- the card's rows, top first
local shown = {}             -- the rows currently on the card (layoutCard)
local anim = { t = 0 }
-- How slim the card is drawn right now: 0 full, 1 slim, in between while it
-- changes shape.
local slimP = 0

local isSecret = DUI.IsSecret

local function plainFlag(fn, ...)
    if type(fn) ~= "function" then return false end
    local v = fn(...)
    return not isSecret(v) and v == true
end

-- Any plain truthy answer (not nil, not false).
local function plainSome(fn, ...)
    if type(fn) ~= "function" then return false end
    local v = fn(...)
    return not isSecret(v) and v ~= nil and v ~= false
end

local function ease(p)
    if p <= 0 then return 0 end
    if p >= 1 then return 1 end
    return 1 - (1 - p) ^ 3
end

-- Who and where

-- "leader", "assist" (in a raid), or nil.
function Leader.Rank()
    if not IsInGroup() then return nil end
    if plainFlag(UnitIsGroupLeader, "player") then return "leader" end
    if IsInRaid() and plainFlag(UnitIsGroupAssistant, "player") then return "assist" end
    return nil
end

-- Test mode with the raid or party samples showing. The tab shows beside them
-- as it would for a raid leader.
local function testing()
    return DUI.testMode == true and (DUI.TestPartShown("raid") or DUI.TestPartShown("party"))
end

-- The group frames shown now, or nil (then the game's own raid manager is
-- there, or there's no group).
function Leader.Holder(db)
    db = db or Leader.db
    if not db then return nil end
    local raid, party = ns.Raid.holder, ns.Party.holder
    if testing() then
        if DUI.TestPartShown("raid") and db.raid.enabled then return raid end
        return db.party.enabled and party or nil
    end
    if IsInRaid() or ns.Raid.InParty(db.raid) then return db.raid.enabled and raid or nil end
    return db.party.enabled and party or nil
end

-- Who may use it at all: anyone in a party (the game lets every member mark),
-- or a raid's leader and assists.
function Leader.MayOpen()
    if not IsInGroup() then return false end
    return not IsInRaid() or Leader.Rank() ~= nil
end

-- Whether you're this group's tank: the role you picked, else your spec's. The
-- role reads as secret on a restricted map, so the last plain answer is kept
-- and the tab doesn't vanish as you zone into a dungeon.
function Leader.Tanking()
    local role = UnitGroupRolesAssigned("player")
    if isSecret(role) then return Leader.tanking == true end
    if role ~= "TANK" and role ~= "HEALER" and role ~= "DAMAGER" then role = DUI.Installer.Role() end
    Leader.tanking = role == "TANK"
    return Leader.tanking
end

-- The Show leader tools setting, for someone who isn't leading.
local function shownToMember(db)
    if not Leader.MayOpen() then return false end
    local show = db.leader.show
    if show == "party" then return true end
    return show == "tank" and Leader.Tanking()
end

function Leader.Wanted(db)
    db = db or Leader.db
    if not (db and db.leader and db.leader.enabled) then return false end
    if not Leader.Holder(db) then return false end
    return testing() or Leader.Rank() ~= nil or (Leader.asked == true and Leader.MayOpen()) or shownToMember(db)
end

-- Where the card opens from the tab: the leader.opens setting's side, or on
-- "auto" toward the screen's middle ("right" when the tab is left of the
-- middle, else "left"). down is true when it's above the middle (the card
-- hangs from its top), otherwise the card rises from its bottom, so it stays
-- on screen.
function Leader.Side(frame)
    local db = Leader.db
    local pick = db and db.leader and db.leader.opens
    local x, y
    if frame then x, y = frame:GetCenter() end
    if type(x) ~= "number" then return (pick == "left" and "left" or "right"), true end
    local r = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local side = x * r <= UIParent:GetWidth() / 2 and "right" or "left"
    if pick == "left" or pick == "right" then side = pick end
    return side, y * r >= UIParent:GetHeight() / 2
end

-- The card's sweep

local function stagger()
    return Leader.STAGGER
end

-- A row at its point in the sweep: e = 0 (gone) to 1 (in place).
local function setRise(sec, e)
    sec:SetAlpha(e)
    local rise = Leader.RISE * (1 - e)
    if sec.rise == rise and sec.placedY == sec.y then return end
    sec.rise, sec.placedY = rise, sec.y
    sec:ClearAllPoints()
    sec:SetPoint("TOPLEFT", inner, "TOPLEFT", Leader.PAD, -sec.y - rise)
end

-- A hidden card at its full size. A click in combat can only show it, nothing
-- can resize it then. The next sweep starts from zero anyway.
local function rest()
    card:SetWidth(Leader.WIDTH)
    card:SetAlpha(1)
    for _, sec in ipairs(shown) do setRise(sec, 1) end
end

function Leader.Paint()
    if not card then return end
    local t, open, n = anim.t, Leader.open, #shown
    local w, alpha
    if open then
        w = Leader.WIDTH * ease(t / Motion.NORMAL)
        alpha = ease(t / Motion.FAST)
    else
        w = Leader.WIDTH * (1 - ease(t / Motion.CLOSE))
        alpha = 1 - ease((t - (Motion.CLOSE - Motion.FAST)) / Motion.FAST)
    end
    card:SetWidth(math.max(1, w))
    card:SetAlpha(alpha)
    for k, sec in ipairs(shown) do
        local e
        if open then
            e = ease((t - Leader.LEAD - (k - 1) * stagger()) / Motion.NORMAL)
        else
            e = 1 - ease((t - (n - k) * stagger() / 2) / Motion.FAST)
        end
        setRise(sec, e)
    end
end

local function length()
    if not Leader.open then return Motion.CLOSE end
    return Leader.LEAD + math.max(0, #shown - 1) * stagger() + Motion.NORMAL
end

-- Opened manually and closed again: the tab goes too, unless it's yours anyway.
function Leader.Unask()
    if Leader.open or not Leader.asked then return end
    Leader.asked = nil
    DUI.AfterCombat(Leader.Place, "leader:place")
end

local function finish()
    driver:SetScript("OnUpdate", nil)
    anim.t = length()
    Leader.Paint()
    card:SetShown(Leader.open == true)
    if not Leader.open then rest() end
    Leader.Unask()
end

local function tick(_, dt)
    -- PLAYER_REGEN_DISABLED already finished it. Nothing moves in combat.
    if InCombatLockdown() then return driver:SetScript("OnUpdate", nil) end
    anim.t = anim.t + dt
    if anim.t >= length() then return finish() end
    Leader.Paint()
end

local function paintTab()
    if not tab then return end
    local lit = Leader.open or tab:IsMouseOver()
    if lit then
        tab.crown:SetVertexColor(Style.Accent())
    else
        local c = Style.INK.LABEL
        DUI.Palette.Paint(tab.crown, "SetVertexColor", c, 1)
    end
end

local function start(open)
    local was = card:IsShown() and driver:GetScript("OnUpdate") ~= nil
    local share = math.min(1, math.max(0, (card:GetWidth() or 0) / Leader.WIDTH))
    Leader.open = open
    if was then
        -- Reversed partway, so continue from the card's current width.
        anim.t = open and Motion.NORMAL * (1 - (1 - share) ^ (1 / 3)) or Motion.CLOSE * (1 - share ^ (1 / 3))
    else
        anim.t = 0
    end
    card:Show()
    paintTab()
    if not Motion.On() then return finish() end
    Leader.Paint()
    driver:SetScript("OnUpdate", tick)
end

-- Out of combat only, since the card holds secure buttons.
function Leader.Open()
    if not card or Leader.open or InCombatLockdown() then return end
    Leader.Refresh()
    start(true)
end

function Leader.Close(now)
    if not card or not Leader.open or InCombatLockdown() then return end
    if DUI.Pad then DUI.Pad.Leaving(card) end   -- before the Hide, see Pad.Leaving
    start(false)
    if now then finish() end
end

function Leader.Toggle()
    if Leader.open then Leader.Close() else Leader.Open() end
end

function Leader.IsOpen() return Leader.open == true end

-- What's on it

-- A section's title sits just above its buttons, so the slim card can fade it
-- out and close the gap without moving the buttons inside their section.
local function title(sec, text)
    sec.title = Style.Text(sec, Style.SIZE.small, "LEFT")
    sec.title:SetPoint("BOTTOMLEFT", sec, "TOPLEFT", 0, Leader.TITLE_GAP)
    sec.title:SetText(DUI.Style.Upper(text))
    Style.InkText(sec.title, "pop")
    return Style.SIZE.small + Leader.TITLE_GAP
end

local function newSection(text)
    local sec = CreateFrame("Frame", nil, inner)
    sec:SetWidth(Leader.WIDTH - 2 * Leader.PAD)
    sec.top = 0
    sec.head = text and title(sec, text) or 0
    sections[#sections + 1] = sec
    return sec
end

-- Plain buttons sized by their words, so a long text in another language gets
-- the room it needs. Buttons that don't fit on one line wrap onto the next, and
-- each line shares its spare width out equally.
Leader.BUTTON_PAD = 16 -- room beside a button's text

-- Splits widths (in order) into lines that fit in `room`, with `gap` between.
function Leader.Wrap(widths, room, gap)
    local lines, line, used = {}, {}, 0
    for i, w in ipairs(widths) do
        local add = (#line > 0) and (gap + w) or w
        if #line > 0 and used + add > room then
            lines[#lines + 1] = line
            line, used, add = {}, 0, w
        end
        line[#line + 1] = i
        used = used + add
    end
    if #line > 0 then lines[#lines + 1] = line end
    return lines
end

-- Icons in place of words. The button's name lives in its tooltip. Returns
-- the strip's width.
Leader.ICON_SIZE = 16
Leader.ICON_GAP = 6
function Leader.iconStrip(b, icons)
    local n, x = #icons, 0
    local strip = CreateFrame("Frame", nil, b)
    strip:SetSize(n * Leader.ICON_SIZE + (n - 1) * Leader.ICON_GAP, Leader.ICON_SIZE)
    strip:SetPoint("CENTER", b, "CENTER", 0, 0)
    for _, ic in ipairs(icons) do
        local t = strip:CreateTexture(nil, "OVERLAY")
        t:SetTexture(ic[1])
        if ic[2] then t:SetTexCoord(ic[2], ic[3], ic[4], ic[5]) end
        t:SetSize(Leader.ICON_SIZE, Leader.ICON_SIZE)
        t:SetPoint("LEFT", strip, "LEFT", x, 0)
        x = x + Leader.ICON_SIZE + Leader.ICON_GAP
        -- A one-color icon follows the accent, painted again when shown.
        if ic.accent then
            Style.PaintAccent(t, 1)
            b:HookScript("OnShow", function() Style.PaintAccent(t, 1) end)
        end
    end
    -- Dims with the button.
    local off = b.SetOff
    function b.SetOff(on)
        off(on)
        strip:SetAlpha(on and 0.45 or 1)
    end
    return strip:GetWidth()
end

-- Where each button goes in `room` width: { x, y, w } per button, and the
-- section's height.
local function rowSpots(list, room)
    local widths = {}
    for i, it in ipairs(list) do widths[i] = math.min(room, it.width) end
    local lines = Leader.Wrap(widths, room, Leader.GAP)
    local spots = {}
    for row, line in ipairs(lines) do
        local used = (#line - 1) * Leader.GAP
        for _, i in ipairs(line) do used = used + widths[i] end
        local extra = (room - used) / #line
        local x, y = 0, (row - 1) * (Leader.BUTTON_H + Leader.GAP)
        for _, i in ipairs(line) do
            spots[i] = { x, y, widths[i] + extra }
            x = x + widths[i] + extra + Leader.GAP
        end
    end
    return spots, #lines * Leader.BUTTON_H + (#lines - 1) * Leader.GAP
end

-- Lays a row out at p between its full spots and its slim ones (the slim
-- card's first row leaves room for the chevron).
local function placeRow(sec, p)
    local full, slim = sec.spots, sec.slimSpots or sec.spots
    for i, it in ipairs(sec.list) do
        local a, b = full[i], slim[i]
        local btn = it.button
        btn:SetWidth(a[3] + (b[3] - a[3]) * p)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", sec, "TOPLEFT", a[1] + (b[1] - a[1]) * p, -(a[2] + (b[2] - a[2]) * p))
    end
    local h = sec.fullH + ((sec.slimH or sec.fullH) - sec.fullH) * p
    sec:SetHeight(h)
end

local function buttonRow(sec, list)
    local room = sec:GetWidth()
    for _, it in ipairs(list) do
        local b = W.Button(sec, it.icons and "" or it.text, Leader.BUTTON_H)
        it.button = b
        local tw = b.text:GetStringWidth()
        if type(tw) ~= "number" then tw = 0 end
        if it.icons then tw = Leader.iconStrip(b, it.icons) end
        -- Never wider than the card, so a very long text is cut, not spilled.
        it.width = math.ceil(tw) + Leader.BUTTON_PAD
        b.text:SetWordWrap(false)
        b.text:ClearAllPoints()
        b.text:SetPoint("LEFT", b, "LEFT", 4, 0)
        b.text:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    end
    sec.list = list
    sec.spots, sec.fullH = rowSpots(list, room)
    placeRow(sec, 0)
    for _, it in ipairs(list) do
        local b = it.button
        b:SetScript("OnClick", it.click)
        if it.tip then
            b:HookScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                DUI.Tips.Clear()
                DUI.Tips.Title(it.text)
                DUI.Tips.Text(it.tip)
                DUI.Tips.Flush(GameTooltip)
                GameTooltip:Show()
            end)
            b:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
    end
end

local function markTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    DUI.Tips.Clear()
    DUI.Tips.Title(self.tipTitle)
    for _, h in ipairs(self.tipHints) do DUI.Tips.Hint(h) end
    DUI.Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

local function markButton(sec, name, icon, x)
    local b = CreateFrame("Button", name, sec, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetSize(Leader.MARK, Leader.MARK)
    b:SetPoint("TOPLEFT", sec, "TOPLEFT", x, -sec.top)
    Style.Shell(b, { borderPx = Leader.BORDER, noBevel = true })
    local T = DUI.Pixel.Px(b, Leader.BORDER)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture(icon)
    b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", T, -T)
    b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -T, T)
    b:SetScript("OnEnter", markTip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:HookScript("OnMouseDown", function(self) Motion.Bump(self.icon, 0.88) end)
    return b
end

-- The beacon under a world marker's icon (Leader.BEACON).
local function beacon(b, icon)
    local c = Leader.BEACON[icon]
    local T = DUI.Pixel.Px(b, Leader.BORDER)
    local room = Leader.MARK - 2 * T
    local beam = b:CreateTexture(nil, "ARTWORK", nil, -2)
    beam:SetTexture(Leader.BEAM)
    beam:SetBlendMode("ADD")
    DUI.Palette.Paint(beam, "SetVertexColor", c, 1)
    beam:SetAlpha(Leader.BEAM_ALPHA)
    beam:SetSize(Leader.BEAM_W, room)
    beam:SetPoint("BOTTOM", b, "BOTTOM", 0, T)
    local pool = b:CreateTexture(nil, "ARTWORK", nil, -1)
    pool:SetTexture(Leader.POOL)
    pool:SetBlendMode("ADD")
    DUI.Palette.Paint(pool, "SetVertexColor", c, 1)
    pool:SetAlpha(Leader.POOL_ALPHA)
    pool:SetSize(room + 2 * T, Leader.POOL_H)
    pool:SetPoint("BOTTOM", b, "BOTTOM", 0, T)
    -- The icon stands on the pool.
    b.icon:ClearAllPoints()
    b.icon:SetSize(room - Leader.LIFT, room - Leader.LIFT)
    b.icon:SetPoint("TOP", b, "TOP", 0, -T)
    b:HookScript("OnEnter", function() Motion.Fade(pool, Leader.POOL_ALPHA, 1, Motion.FAST) end)
    b:HookScript("OnLeave", function() Motion.Fade(pool, 1, Leader.POOL_ALPHA, Motion.FAST) end)
    b.beacon = { pool = pool, beam = beam }
end

local function markerName(i)
    return _G["RAID_TARGET_" .. i] or tostring(i)
end

local function markerRow(sec, prefix, order, iconOf, setup, clearSetup)
    local x = 0
    for k, n in ipairs(order) do
        local b = markButton(sec, prefix .. k, Leader.ICON:format(iconOf(n)), x)
        setup(b, n)
        x = x + Leader.MARK + Leader.MARK_GAP
    end
    local c = markButton(sec, prefix .. "Clear", Leader.CLEAR_ICON, x - Leader.MARK_GAP + Leader.CLEAR_GAP)
    clearSetup(c)
    sec:SetHeight(sec.top + Leader.MARK)
end

-- The tab's click in combat, in the restricted environment. "fight" is the tab's own
-- flag (set on combat events), not the snippet's PlayerInCombat, which reads
-- UnitAffectingCombat. That can differ from the lockdown the tab's own OnClick
-- checks, and both would toggle.
Leader.TOGGLE = [[
    if self:GetAttribute("fight") then
        local card = self:GetFrameRef("card")
        if card:IsShown() then card:Hide() else card:Show() end
    end
]]

local function build()
    tab = CreateFrame("Button", "DaylightUILeaderTab", UIParent, "SecureHandlerStateTemplate")
    tab:SetSize(Leader.TAB[1], Leader.TAB[2])
    tab:SetFrameStrata("LOW")
    Style.Shell(tab, { borderPx = Leader.BORDER })
    tab.crown = tab:CreateTexture(nil, "OVERLAY")
    tab.crown:SetTexture(DUI.MEDIA .. ns.UF.STATUS.leader.file)
    tab.crown:SetSize(Leader.CROWN, Leader.CROWN)
    tab.crown:SetPoint("CENTER", tab, "CENTER", 0, 0)
    tab:RegisterForDrag("LeftButton")
    -- Shift-drag moves it (out of combat only, since the card is protected).
    -- It stays where it's dropped, as in unlock mode.
    tab:SetScript("OnDragStart", function(self)
        if InCombatLockdown() or not IsShiftKeyDown() then return end
        self.moving = true
        GameTooltip:Hide()
        Leader.Close()
        self:StartMoving()
    end)
    tab:SetScript("OnDragStop", function(self)
        if not self.moving then return end
        self.moving = nil
        self:StopMovingOrSizing()
        -- The click from releasing the drag isn't a real click.
        self.dropped = GetTime()
        DUI.Movers.Save(Leader.MOVER, true)
    end)
    tab:SetScript("OnClick", function(self)
        if self.dropped == GetTime() then return end
        Motion.Bump(self.crown, 0.85)
        DUI.Sound.Play("click")
        if InCombatLockdown() then
            -- The snippet already did it, so just update the flag here.
            Leader.open = card:IsShown()
            return paintTab()
        end
        Leader.Toggle()
    end)
    tab:SetScript("OnEnter", function(self)
        paintTab()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        DUI.Tips.Clear()
        DUI.Tips.Title(L["Leader tools"])
        DUI.Tips.Hint(Leader.open and L["Click: close"] or L["Click: open"])
        if not InCombatLockdown() then DUI.Tips.Hint(L["Shift-drag: move"]) end
        DUI.Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function()
        paintTab()
        GameTooltip:Hide()
    end)
    tab:Hide()

    card = CreateFrame("Frame", "DaylightUILeaderCard", tab)
    -- Above the party frames it sits beside (their strata can be raised).
    card:SetFrameStrata("HIGH")
    card:SetFrameLevel(tab:GetFrameLevel() + 2)
    Style.Shell(card, { window = true })
    card:Hide()
    clip = CreateFrame("Frame", nil, card)
    clip:SetAllPoints(card)
    clip:SetClipsChildren(true)
    inner = CreateFrame("Frame", nil, clip)
    inner:SetWidth(Leader.WIDTH)
    driver = CreateFrame("Frame", nil, card)
    tab:SetFrameRef("card", card)
    SecureHandlerWrapScript(tab, "OnClick", tab, Leader.TOGGLE)

    local ready = newSection(L["Ready@@readiness"])
    Leader.readyButtons = {
        { text = READY_CHECK or L["Ready check"], icons = { { Leader.READY_ICON, accent = true } },
          click = function() Leader.ReadyCheck() end,
          tip = L["Asks everyone if they are ready."] },
        { text = ROLE_POLL or L["Role check"], icons = Leader.RoleIcons(),
          click = function() InitiateRolePoll() end,
          tip = L["Asks everyone to pick tank, healer or damage."] },
    }
    buttonRow(ready, Leader.readyButtons)
    -- Slim, the chevron sits at the end of this row, so the row leaves it room.
    ready.slimSpots, ready.slimH = rowSpots(Leader.readyButtons,
        ready:GetWidth() - (Leader.SLIM_BUTTON - Leader.SLIM_INSET) - Leader.GAP)
    -- Ready check, role check and the pull are the leader's: someone else's
    -- card leaves them off (layoutCard).
    ready.lead = true
    Leader.readySection = ready
    slimButton = W.IconButton(inner, "ui-chevron.png", function()
        return Leader.Slim() and L["Full leader tools"] or L["Slim leader tools"]
    end, function()
        if InCombatLockdown() then return end
        DUI:Set("UnitFrames", "leader.slim", not Leader.Slim())
    end, Leader.SLIM_BUTTON, function()
        if InCombatLockdown() then return L["Changes after the fight."] end
        return Leader.Slim() and L["Brings back the titles."] or L["Drops the titles for a smaller card."]
    end)
    slimButton:SetFrameLevel(inner:GetFrameLevel() + 5)
    Leader.slimButton = slimButton

    local pull = newSection(L["Pull timer"])
    Leader.pullButtons = {}
    for _, s in ipairs(Leader.PULLS) do
        Leader.pullButtons[#Leader.pullButtons + 1] = {
            text = tostring(s),
            click = function() Leader.Countdown(s) end,
            tip = string.format(L["Counts down %d seconds for the whole group."], s),
        }
    end
    Leader.pullButtons[#Leader.pullButtons + 1] = { text = CANCEL or L["Cancel"], click = function() Leader.Countdown(0) end }
    buttonRow(pull, Leader.pullButtons)
    pull.lead = true

    local target = newSection(L["Target markers"])
    markerRow(target, "DaylightUILeaderTarget", Leader.TARGET_ORDER, function(n) return n end,
        function(b, n)
            -- Same as the marker bar, which works in game: the marker's own command.
            b:SetAttribute("type", "macro")
            b:SetAttribute("macrotext", "/tm " .. n)
            b.tipTitle = markerName(n)
            b.tipHints = { L["Click: mark your target"] }
        end,
        function(c)
            c:SetAttribute("type", "macro")
            c:SetAttribute("macrotext", "/tm 0")
            c.tipTitle = L["Clear marker"]
            c.tipHints = { L["Click: take your target's marker off"] }
        end)

    local world = newSection(L["World markers"])
    markerRow(world, "DaylightUILeaderWorld", Leader.WORLD_ORDER, function(n) return Leader.WORLD_ICON[n] end,
        function(b, n)
            -- The game's own secure action (worldmarker in SecureTemplates.lua).
            b:SetAttribute("type", "worldmarker")
            b:SetAttribute("marker", n)
            b:SetAttribute("action1", "set")
            b:SetAttribute("action2", "clear")
            beacon(b, Leader.WORLD_ICON[n])
            b.tipTitle = markerName(Leader.WORLD_ICON[n])
            b.tipHints = { L["Click: place it on the ground"], L["Right-click: take it away"] }
        end,
        function(c)
            c:SetAttribute("type", "worldmarker")
            c:SetAttribute("action", "clear")
            c.tipTitle = L["Clear world markers"]
            c.tipHints = { L["Click: take every world marker away"] }
        end)

    Leader.markerSections = { target, world }
    Leader.tab, Leader.card, Leader.driver = tab, card, driver
    Leader.SetupPad()
    -- Its handle shows while the tools are on and the group frames are up.
    DUI.Movers.Register(tab, Leader.MOVER, "Leader Tools", Leader.HOME, {
        active = function()
            local db = Leader.db
            return db ~= nil and db.leader.enabled == true and Leader.Holder(db) ~= nil
        end,
    })
end

function Leader.Slim()
    local db = Leader.db
    return db ~= nil and db.leader ~= nil and db.leader.slim == true
end

-- Whether the game's group calls are yours: leader, a raid's assist, or practice.
function Leader.Leading()
    return Leader.Rank() ~= nil or Leader.Practicing()
end

-- Lays the rows down the card at slimP and sizes it. Out of combat only.
local function layoutCard()
    local p = slimP
    local gap = Leader.SECTION_GAP + (Leader.SLIM_GAP - Leader.SECTION_GAP) * p
    local y = Leader.PAD
    local leading = Leader.Leading()
    -- Without the ready row the chevron keeps the first title's spot, slim too.
    local chevronRow = leading and 1 or 0
    wipe(shown)
    for _, sec in ipairs(sections) do
        local on = leading or not sec.lead
        sec:SetShown(on)
        if on then
            y = y + sec.head * ((#shown == 0 and chevronRow == 0) and 1 or (1 - p))
            if sec.list then placeRow(sec, p) end
            if sec.title then sec.title:SetAlpha(1 - p) end
            sec.y = y
            y = y + sec:GetHeight() + gap
            shown[#shown + 1] = sec
        end
    end
    local h = y - gap + Leader.PAD
    inner:SetHeight(h)
    card:SetHeight(h)
    -- The chevron: beside the first title when full, at the end of the first
    -- row when slim. It points up to fold the card, down to open it out.
    local fullTop = Leader.PAD + Style.SIZE.small / 2 - Leader.SLIM_BUTTON / 2
    local slimTop = Leader.PAD + Leader.BUTTON_H / 2 - Leader.SLIM_BUTTON / 2
    slimButton:ClearAllPoints()
    local q = p * chevronRow
    slimButton:SetPoint("TOPRIGHT", inner, "TOPRIGHT", -Leader.PAD + Leader.SLIM_INSET,
        -(fullTop + (slimTop - fullTop) * q))
    slimButton.icon:SetRotation(math.pi * (1 - p))
    if Leader.open and not (driver and driver:GetScript("OnUpdate")) then
        for _, sec in ipairs(shown) do setRise(sec, 1) end
    end
end

-- Eases the card between its full and slim shapes. Only out of combat: the
-- card holds secure buttons, so a fight starting finishes it at once.
local function morph(to)
    if not morpher then
        morpher = CreateFrame("Frame", nil, card)
        Leader.morpher = morpher
    end
    local from, t = slimP, 0
    local dur = Motion.NORMAL * math.abs(to - from)
    if not Motion.On() or dur <= 0 then
        morpher:SetScript("OnUpdate", nil)
        slimP = to
        return layoutCard()
    end
    morpher:SetScript("OnUpdate", function(self, dt)
        t = t + dt
        if InCombatLockdown() then return self:SetScript("OnUpdate", nil) end
        local done = t >= dur
        slimP = done and to or from + (to - from) * ease(t / dur)
        if done then self:SetScript("OnUpdate", nil) end
        layoutCard()
        if done then Style.LayoutShell(Style.GetShell(card)) end
    end)
end

-- The shape the setting asks for: eased while the card is open, else at once.
local function shape()
    local to = Leader.Slim() and 1 or 0
    if to ~= slimP and card:IsShown() and Leader.open then return morph(to) end
    if morpher then morpher:SetScript("OnUpdate", nil) end
    slimP = to
end

local function finishMorph()
    if not (morpher and morpher:GetScript("OnUpdate")) then return end
    morpher:SetScript("OnUpdate", nil)
    slimP = Leader.Slim() and 1 or 0
    layoutCard()
    Style.LayoutShell(Style.GetShell(card))
end

-- The game's countdown, remembered so the pull timer recognizes one you started. In
-- practice mode (test mode, no group) the pull timer runs on its own.
function Leader.Countdown(seconds)
    if Leader.Practicing() then return ns.Pull.Start(seconds) end
    if not C_PartyInfo then return end
    Leader.sent = { at = GetTime(), seconds = seconds }
    C_PartyInfo.DoCountdown(seconds)
end

function Leader.ReadyCheck()
    if Leader.Practicing() then return Leader.PracticeReady() end
    if C_PartyInfo then C_PartyInfo.DoReadyCheck() end
end

-- Practice: test mode's sample group, with no group of your own. Ready check
-- and the pull timer run on the samples instead of asking the game, which has
-- no group to ask. /dui leader runs both.

Leader.PRACTICE_ANSWERS = 3  -- sample answers trickle in over this many seconds
Leader.PRACTICE_END = 4      -- when the sample check ends
Leader.PRACTICE_PULL = 5     -- /dui leader: the pull starts this long after the check
Leader.PRACTICE_SECONDS = 10

local practice = 0           -- each practice run's number; a newer run or test mode ending stops the old one

function Leader.Practicing()
    return DUI.testMode == true and not IsInGroup()
end

local function sampleTiles()
    local list = {}
    for _, g in ipairs({ ns.Raid.group, ns.Party.group }) do
        for _, b in ipairs(g and g.preview or {}) do
            if b:IsShown() and type(b.test) == "table" then list[#list + 1] = b end
        end
    end
    return list
end

-- A ready check on the sample tiles: everyone starts "waiting", then most answer
-- ready, some not, and a few never do (not ready once it ends). They clear
-- READY_HOLD seconds later, like a real check.
function Leader.PracticeReady()
    practice = practice + 1
    local mine, tiles = practice, sampleTiles()
    local function set(b, status)
        if mine ~= practice or not DUI.testMode or type(b.test) ~= "table" then return end
        b.test.ready = status
        ns.UF.UpdateReady(b, b.test, true)
    end
    for _, b in ipairs(tiles) do
        set(b, "waiting")
        local roll = math.random()
        if roll > 0.125 then
            local answer = roll > 0.25 and "ready" or "notready"
            C_Timer.After(0.3 + math.random() * Leader.PRACTICE_ANSWERS, function() set(b, answer) end)
        end
    end
    C_Timer.After(Leader.PRACTICE_END, function()
        local all = true
        for _, b in ipairs(tiles) do
            if type(b.test) == "table" and b.test.ready == "waiting" then set(b, "notready") end
            if type(b.test) ~= "table" or b.test.ready ~= "ready" then all = false end
        end
        if all and mine == practice and DUI.testMode then ns.Moments.AllReady(tiles) end
    end)
    C_Timer.After(Leader.PRACTICE_END + ns.UF.READY_HOLD, function()
        for _, b in ipairs(tiles) do set(b, nil) end
    end)
end

-- /dui leader test [party]: the sample raid (or party) with the drawer open, a
-- ready check, then a pull.
function Leader.Practice(kind)
    if IsInGroup() then
        DUI.Print(L["You're in a group: the leader tools work for real. Leave the group to practice with sample members."])
        return
    end
    if not DUI.SetTestSolo({ kind == "party" and "party" or "raid" }) then return end
    -- Test mode lays the samples out after its combat check, so wait a frame.
    C_Timer.After(0, function()
        if not Leader.Practicing() then return end
        Leader.Open()
        Leader.PracticeReady()
        local mine = practice
        C_Timer.After(Leader.PRACTICE_PULL, function()
            if mine == practice and Leader.Practicing() then ns.Pull.Start(Leader.PRACTICE_SECONDS) end
        end)
    end)
end

-- /dui leader: opens or closes the drawer, for whoever may use it now.
function Leader.Command()
    if InCombatLockdown() then
        DUI.Print(L["The leader tools open after the fight."])
        return
    end
    if Leader.open then return Leader.Close() end
    local db = Leader.db
    if not (db and db.leader and db.leader.enabled) then
        DUI.Print(string.format(L["The leader tools are off: turn them on in /dui › %s."], DUI.Options.Where("UnitFrames.leader") or L["Leader tools"]))
        return
    end
    if not testing() then
        if not IsInGroup() then
            DUI.Print(L["Join a group to use the leader tools, or try them with /dui leader test."])
            return
        end
        if not Leader.MayOpen() then
            DUI.Print(L["In a raid, only the leader and assists can use the leader tools."])
            return
        end
    end
    if not Leader.Holder(db) then
        DUI.Print(L["The leader tools sit beside Daylight UI's party or raid frames, which are off."])
        return
    end
    Leader.asked = true
    if not tab then build() end
    Leader.Place()
    Leader.Open()
end

DUI.RegisterCommand("leader", function(rest)
    local word, kind = string.match(string.lower(rest or ""), "^(%S*)%s*(%S*)")
    if word == "test" then return Leader.Practice(kind) end
    Leader.Command()
end, L["/dui leader - open or close the leader tools; /dui leader test (or test party) tries them with sample members"])

-- The game refuses a ready check or a countdown from an addon during chat
-- lockdown (a boss fight, a keystone, a PvP match). Being in a dungeon or raid
-- isn't enough, so DUI.Restricted is the wrong question here: it is true there
-- between fights too, for what the game hides on those maps.
local fighting = false       -- InCombatLockdown still says no while a fight's first event runs
function Leader.CallsBlocked()
    return fighting or InCombatLockdown()
        or (C_ChatInfo ~= nil and plainFlag(C_ChatInfo.InChatMessagingLockdown))
end

-- What can be pressed now. The game's calls wait out combat and chat lockdown.
-- Role check isn't for a finder group or a battleground (the game's manager has
-- the same rule).
function Leader.Refresh()
    if not card then return end
    -- A party member who opened it manually only gets the markers.
    local blocked = Leader.CallsBlocked() or not Leader.Leading()
    for _, it in ipairs(Leader.readyButtons) do it.button.SetOff(blocked) end
    for _, it in ipairs(Leader.pullButtons) do it.button.SetOff(blocked) end
    -- UnitInBattleground returns the player's slot number, or nil.
    local noPoll = plainFlag(HasLFGRestrictions) or plainSome(UnitInBattleground, "player")
    -- Practice has no group to ask.
    Leader.readyButtons[2].button.SetOff(blocked or noPoll or Leader.Practicing())
    -- The card can't change shape in a fight, so its chevron dims like the calls.
    slimButton:SetAlpha(InCombatLockdown() and 0.45 or 1)
    paintTab()
end

-- Shows or hides the tab (its position comes from its mover) and points the
-- card toward the screen's middle. Out of combat only.
-- What Leader.Place last laid the tab and card out from. A roster update that
-- changes none of it only refreshes the buttons: a filling raid sends many,
-- and each place re-laid both shells.
local placed = {}
local function placeState()
    local side, down = Leader.Side(tab)
    return Leader.db, Leader.Wanted(Leader.db), side, down, Leader.Slim(), Leader.Leading(), Leader.open == true,
        tab:IsShown(), tab:GetAlpha() >= 1, card:IsShown()
end
local function samePlace()
    if not (tab and card and placed.ok) or tab.leaving then return false end
    local db, wanted, side, down, slim, leading, open, shown, full, cardShown = placeState()
    return placed.db == db and placed.wanted == wanted and placed.side == side and placed.down == down
        and placed.slim == slim and placed.leading == leading and placed.open == open
        and placed.shown == shown and placed.full == full and placed.card == cardShown
end
local function notePlace()
    placed.db, placed.wanted, placed.side, placed.down, placed.slim, placed.leading, placed.open,
        placed.shown, placed.full, placed.card = placeState()
    placed.ok = true
end

function Leader.Place()
    if not tab then return end
    placed.ok = false
    local db = Leader.db
    if not Leader.Wanted(db) then
        if driver then driver:SetScript("OnUpdate", nil) end
        local function gone()
            Leader.open = false
            card:Hide()
            rest()
            tab:Hide()
        end
        if not tab:IsShown() or not Motion.On() then return gone() end
        -- Fades away along with the card, then hides out of combat.
        tab.leaving = true
        Motion.Fade(tab, tab:GetAlpha(), 0, Motion.FAST)
        C_Timer.After(Motion.FAST, function()
            if tab.leaving and not InCombatLockdown() then gone() end
        end)
        return
    end
    tab.leaving = nil
    local side, down = Leader.Side(tab)
    Leader.side = side
    local v = down and "TOP" or "BOTTOM"
    card:ClearAllPoints()
    inner:ClearAllPoints()
    if side == "right" then
        card:SetPoint(v .. "LEFT", tab, v .. "RIGHT", Leader.SPACE, 0)
        inner:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, 0)
    else
        card:SetPoint(v .. "RIGHT", tab, v .. "LEFT", -Leader.SPACE, 0)
        inner:SetPoint("TOPRIGHT", clip, "TOPRIGHT", 0, 0)
    end
    Style.LayoutShell(Style.GetShell(tab))
    shape()
    layoutCard()
    Style.LayoutShell(Style.GetShell(card))
    if not tab:IsShown() or tab:GetAlpha() < 1 then
        local from = tab:IsShown() and tab:GetAlpha() or 0
        tab:SetAlpha(from)
        tab:Show()
        Motion.Fade(tab, from, 1, Motion.NORMAL)
    end
    if Leader.open then
        anim.t = length()
        Leader.Paint()
    elseif not card:IsShown() then
        rest()
    end
    Leader.Refresh()
    notePlace()
end

function Leader.Apply(db)
    Leader.db = db
    DUI.AfterCombat(function()
        -- Created once the tools are on, so unlock mode has its handle.
        if not tab and db.leader.enabled then build() end
        Leader.Place()
        DUI.Movers.Recheck(Leader.MOVER)
    end, "leader:place")
end

local function replace()
    if Leader.db then Leader.Apply(Leader.db) end
end

-- Controller (the game's controller mode, Pad.Features). The game's left menu button opens its raid manager (the leader
-- tools) while it's shown and no window has the D-pad; Daylight UI hides that
-- manager, so the same button opens this card instead, which then takes the
-- D-pad like any Daylight UI window (B closes it). Bound only while that
-- holds; the bindings can't change in a fight, where a bound button clicks
-- the tab and its snippet shows or hides the card. A world marker waits for
-- a spot on the ground: while one does, A places it (the game's manager binds
-- the same command for the same reason).
local padOpen, padPlace
local bound, placing = false, false -- what's bound now, so a binding only changes when it has to

local function padManager()
    local pad = DUI.Pad
    if not (pad and pad.Features()) then return nil end
    return GamepadMode and GamepadMode.FrameControlsManager or nil
end

function Leader.PadBind()
    if not padOpen or InCombatLockdown() then return end
    local m = padManager()
    -- Mouse and keyboard: nothing to do, apart from letting go once of a
    -- binding left from controller mode.
    if not m and not bound and not placing then return end
    local open = m ~= nil and type(m.shownFrames) == "table" and #m.shownFrames == 0
        and tab ~= nil and tab:IsShown() and not Leader.open
    if open ~= bound then
        bound = open
        if open then
            SetOverrideBindingClick(padOpen, true, DUI.Pad.KeyOf("MENU_LEFT"), "DaylightUILeaderTab")
        else
            ClearOverrideBindings(padOpen)
        end
    end
    local place = m ~= nil and card ~= nil and m.isUIFocused and m.focusedFrame == card and SpellIsTargeting() or false
    if place ~= placing then
        placing = place
        if place then
            SetOverrideBinding(padPlace, true, DUI.Pad.KeyOf("A"), "CAMERAORSELECTORMOVE")
        else
            ClearOverrideBindings(padPlace)
        end
    end
end

-- Whether the left menu button (bound) and A (placing) are bound now (tests).
function Leader.PadBound() return bound, placing end

-- Set up in every profile; with mouse and keyboard the game's button stays as
-- it is and nothing is bound.
function Leader.SetupPad()
    if padOpen or not DUI.Pad then return end
    padOpen = CreateFrame("Frame")
    padPlace = CreateFrame("Frame")
    DUI.Pad.Follow(card, function() Leader.Close() end)
    tab:HookScript("OnShow", Leader.PadBind)
    tab:HookScript("OnHide", Leader.PadBind)
    if EventRegistry and EventRegistry.RegisterCallback then
        DUI.SafeCall(EventRegistry.RegisterCallback, EventRegistry, "Gamepad.RefreshFrameFocus", Leader.PadBind, Leader)
    end
    DUI.RegisterEvent("CURRENT_SPELL_CAST_CHANGED", Leader.PadBind)
    DUI.RegisterEvent("PLAYER_REGEN_ENABLED", Leader.PadBind)
    DUI.RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION", function() C_Timer.After(0, Leader.PadBind) end)
    Leader.PadBind()
end

-- A filling raid sends dozens of roster updates at once, so place once on the
-- next frame (Units.lua's later() does the same for the tiles).
local replaceDue = false
local function replaceNow()
    replaceDue = false
    -- In a fight the place waits for its end anyway (Leader.Apply).
    if not InCombatLockdown() and samePlace() then Leader.Refresh() else replace() end
end
local function replaceSoon()
    if replaceDue then return end
    replaceDue = true
    C_Timer.After(0, replaceNow)
end

-- Combat finishes a sweep instantly (protected changes are still allowed during
-- this event), then the game's calls dim.
DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    if driver and driver:GetScript("OnUpdate") then finish() end
    if card then finishMorph() end
    if tab then tab:SetAttribute("fight", true) end
    fighting = true
    Leader.Refresh()
end)
DUI.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    if tab then tab:SetAttribute("fight", nil) end
    fighting = false
    Leader.Unask()
    Leader.Refresh()
end)
-- The event comes just before a restriction starts, so the answer is read on the
-- next frame.
DUI.RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", function() C_Timer.After(0, Leader.Refresh) end)
DUI.RegisterEvent("PARTY_LEADER_CHANGED", replaceSoon)
DUI.RegisterEvent("GROUP_ROSTER_UPDATE", replaceSoon)
DUI.RegisterEvent("PLAYER_ROLES_ASSIGNED", replaceSoon)
DUI.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", replaceSoon)
DUI.RegisterEvent("PLAYER_ENTERING_WORLD", replace)
DUI.On("MoverApplied", function(key)
    if key == "unitframes.raid" or key == "unitframes.party" or key == Leader.MOVER then replace() end
end)
DUI.On("TestModeChanged", function(on)
    if not on then practice = practice + 1 end
    replace()
end)
DUI.On("StyleChanged", function()
    if not card then return end
    for _, sec in ipairs(sections) do
        if sec.title then Style.InkText(sec.title, "pop") end
    end
    paintTab()
end)
