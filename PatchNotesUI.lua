-- The What's new page in /dui, drawn from DUI.PatchNotes, plus the NEW tag on
-- its row in the rail until the newest release's notes are opened. The
-- last version read is saved account-wide (DaylightUIDB.notesSeen). A first
-- install starts caught up.

local _, DUI = ...
local L = DUI.L
local SIZE = DUI.Style.SIZE -- the text size scale

local Notes = {}
DUI.Notes = Notes

Notes.SECTION = "patchnotes"
Notes.KINDS = {
    { key = "new", label = "New" },
    { key = "changed", label = "Changed" },
    { key = "fixed", label = "Fixed" },
}
-- Whose game a line is for (its third value), in the order the page shows them.
-- Two colors of their own, so a player finds their game's part at a glance.
Notes.RETAIL_INK = { 0x7f / 255, 0xb4 / 255, 0xe6 / 255 }
Notes.FOREVER_INK = { 0xe0 / 255, 0xb4 / 255, 0x6a / 255 }
DUI.Palette.Role("patchnotes.retail", Notes.RETAIL_INK)   -- a theme can replace them (Palette.lua)
DUI.Palette.Role("patchnotes.forever", Notes.FOREVER_INK)
Notes.GAMES = {
    { key = "retail", label = "Retail only", ink = Notes.RETAIL_INK },
    { key = "forever", label = "Forever only", ink = Notes.FOREVER_INK },
    { key = "both", label = "Both games", ink = DUI.Style.INK.LABEL },
}
Notes.LAST_WITHOUT_GAME = "3.0.5" -- newer versions must say each line's game
local UNRELEASED = "Unreleased"

-- The newest version that has shipped (the list is newest first).
function Notes.Latest()
    for _, v in ipairs(DUI.PatchNotes or {}) do
        if v.version ~= UNRELEASED then return v.version end
    end
end

local function isGame(key)
    for _, g in ipairs(Notes.GAMES) do if g.key == key then return true end end
    return false
end

-- A version's lines in the order they are drawn: { { game, lines = { { kind, note } } } }.
-- Lines that don't say their game (older versions) come first, with no game.
function Notes.Parts(v)
    local parts = {}
    local function add(game)
        local lines = {}
        for _, kind in ipairs(Notes.KINDS) do
            for _, note in ipairs(v[kind.key] or {}) do
                if (game and note[3] == game.key) or (not game and not isGame(note[3])) then
                    lines[#lines + 1] = { kind.key, note }
                end
            end
        end
        if #lines > 0 then parts[#parts + 1] = { game = game, lines = lines } end
    end
    add(nil)
    for _, g in ipairs(Notes.GAMES) do add(g) end
    return parts
end

-- Problems with a notes list, as text (empty when it's fine).
function Notes.Validate(list)
    local errors = {}
    local function fail(at, why) errors[#errors + 1] = at .. ": " .. why end
    if type(list) ~= "table" then
        fail("PatchNotes", "not a table")
        return errors
    end
    local seen = {}
    for i, v in ipairs(list) do
        local at = "PatchNotes[" .. i .. "]"
        if type(v.version) ~= "string" then
            fail(at, "missing version")
        else
            if seen[v.version] then fail(at, "duplicate version " .. v.version) end
            seen[v.version] = true
            if v.version == UNRELEASED and i ~= 1 then fail(at, "Unreleased must be first") end
        end
        if v.date ~= nil and not (type(v.date) == "string" and string.match(v.date, "^%d%d%d%d%-%d%d%-%d%d$")) then
            fail(at, "date must be YYYY-MM-DD")
        end
        if v.summary ~= nil and type(v.summary) ~= "string" then fail(at, "summary must be text") end
        for _, kind in ipairs(Notes.KINDS) do
            local lines = v[kind.key]
            if lines ~= nil and type(lines) ~= "table" then
                fail(at, kind.key .. " must be a list")
            elseif lines then
                local needsGame = v.version == UNRELEASED or DUI.IsNewerVersion(v.version, Notes.LAST_WITHOUT_GAME)
                for j, line in ipairs(lines) do
                    if type(line) ~= "table" or type(line[1]) ~= "string" or type(line[2]) ~= "string" then
                        fail(at .. "." .. kind.key .. "[" .. j .. "]", "want { area, text }")
                    elseif (needsGame or line[3] ~= nil) and not isGame(line[3]) then
                        fail(at .. "." .. kind.key .. "[" .. j .. "]", 'say its game: "retail", "forever" or "both"')
                    end
                end
            end
        end
    end
    return errors
end

function Notes.IsNew()
    local latest = Notes.Latest()
    return latest ~= nil and DUI.DB.Root().notesSeen ~= latest
end

function Notes.MarkSeen()
    local latest = Notes.Latest()
    if latest then DUI.DB.Root().notesSeen = latest end
end

-- A first install has nothing to catch up on.
function Notes.OnLogin()
    if DUI.DB.fresh and DUI.DB.Root().notesSeen == nil then Notes.MarkSeen() end
end
DUI.On("Login", Notes.OnLogin)


-- The page: one card per version, newest first, flowing in columns on a wide
-- window. Each note line carries a tag for its kind, its area and the
-- player's words. All text uses the Appearance font (Style.FONT), read on
-- every draw so a new pick shows on the next refresh.

-- What each kind's tag reads on this page. The data's "changed" reads as
-- Improved: it's what a player sees got better.
Notes.TAGS = { new = "New", changed = "Improved", fixed = "Fixed" }
-- The Improved tag's warm fill, between the card and the label color.
Notes.IMPROVED_FILL = { 0x2a / 255, 0x26 / 255, 0x20 / 255 }
DUI.Palette.Role("patchnotes.improved", Notes.IMPROVED_FILL)   -- a theme can replace it (Palette.lua)

local WHITE = "Interface\\Buttons\\WHITE8X8"
local HEAD_H = 36            -- a card's title line (click to fold)
local PAD = 14               -- a card's sides
local SUMMARY_TOP, SUMMARY_UNDER = 2, 10
local LINE_PAD, LINE_MIN = 8, 34
local PART_GAP = 12          -- between a line's tag, area and words
local TAG_H, TAG_MIN, TAG_SLANT, TAG_PAD, TAG_TEXT = 18, 74, 5, 9, 11
local AREA_W, AREA_DROP, AREA_UNDER = 96, 2, 4
local GAME_H, GAME_DROP = 34, 14 -- a game's heading, and the air over its words
local TEXT_LINE = 16         -- a note's line height when wrapped
-- Narrower than this, the words get the area's room too: the area moves
-- under the tag. A two-column window gives each note about 170 px otherwise.
local TEXT_MIN = 240

local open = {} -- version -> true/false once clicked (not saved)

local function hasLines(v)
    for _, kind in ipairs(Notes.KINDS) do
        if v[kind.key] and #v[kind.key] > 0 then return true end
    end
    return false
end

-- Unreleased only shows once it has lines.
function Notes.Shown()
    local list = {}
    for _, v in ipairs(DUI.PatchNotes or {}) do
        if v.version ~= UNRELEASED or hasLines(v) then list[#list + 1] = v end
    end
    return list
end

-- Unreleased and the newest release start open, older ones folded.
function Notes.IsOpen(version)
    if open[version] ~= nil then return open[version] end
    return version == UNRELEASED or version == Notes.Latest()
end

function Notes.Toggle(version)
    open[version] = not Notes.IsOpen(version)
    if Notes.row then Notes.row.toggled = version end
    if DUI.OptionsPanel and DUI.OptionsPanel.Refresh then DUI.OptionsPanel.Refresh() end
end

local function setFont(fs, size) DUI.Style.SetFace(fs, DUI.Style.FONT, size, "", 0.7) end

-- Height of a wrapped string, from its length when it can't be measured yet.
local function textHeight(fs, width, line)
    local h = fs.GetStringHeight and fs:GetStringHeight()
    if type(h) == "number" and h > 0 then return math.ceil(h) end
    local w = fs:GetStringWidth()
    if type(w) ~= "number" then w = 0 end
    return math.max(1, math.ceil(w / math.max(1, width))) * line
end

-- A note's tag: a slanted fill cut like the page tabs, its kind in small
-- capitals. New is filled with the Daylight gradient, Improved warm, Fixed plain.
-- Built like W.SlantTab and kept on its own, ready to join the shared widgets.
local function NoteTag(parent)
    local W = DUI.Widgets
    local t = CreateFrame("Frame", nil, parent)
    t:SetSize(TAG_MIN, TAG_H)
    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetTexture(WHITE)
    t.bg:SetAllPoints(t)
    DUI.Style.Clip(t, t.bg, "outer")
    DUI.Style.Slant(t, "both", TAG_SLANT, nil, "left")
    t.text = W.Font(t, W.BODY, TAG_TEXT, DUI.Style.INK.LABEL, "CENTER")
    t.text:SetPoint("CENTER", t, "CENTER", 0, 0)
    function t.Set(kind)
        local C, INK = W.COLORS, DUI.Style.INK
        t.kind = kind
        setFont(t.text, TAG_TEXT)
        t.text:SetText(DUI.Style.Upper(L[Notes.TAGS[kind]]))
        if kind == "new" then
            W.TintDaylight(t.bg)
            W.TextColor(t.text, W.ON_LIGHT)
        elseif kind == "changed" then
            W.Tint(t.bg, Notes.IMPROVED_FILL)
            W.TextColor(t.text, INK.LABEL)
        else
            W.Tint(t.bg, C.control)
            W.TextColor(t.text, INK.TEXT)
        end
        local w = t.text:GetStringWidth()
        if type(w) ~= "number" then w = 0 end
        t:SetWidth(math.max(TAG_MIN, math.ceil(w) + 2 * TAG_PAD))
    end
    return t
end

local function makeLine(card)
    local W, C, INK = DUI.Widgets, DUI.Widgets.COLORS, DUI.Style.INK
    local line = CreateFrame("Frame", nil, card)
    line.rule = line:CreateTexture(nil, "BORDER")
    line.rule:SetTexture(WHITE)
    line.rule:SetHeight(1)
    line.rule:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 0)
    line.rule:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, 0)
    W.Tint(line.rule, C.line)
    line.tag = NoteTag(line)
    line.area = W.Font(line, DUI.Style.FONT, SIZE.small, INK.LABEL)
    line.area:SetWidth(AREA_W)
    line.area.english = true -- notes stay in English (they're posted to Discord too)
    line.text = W.Font(line, DUI.Style.FONT, SIZE.body, INK.TEXT)
    line.text:SetWordWrap(true)
    line.text:SetJustifyV("TOP")
    line.text:SetSpacing(TEXT_LINE - SIZE.body)
    line.text.english = true
    return line
end

-- On a controller Up and Down go from version to version (the options window
-- scrolls each into view). An open version is taller than the view and has
-- nothing to stop on, so without this Down left the page for the list on the
-- left and opened another page.
function Notes.PadAim(card)
    local row = card:GetParent()
    local D, jump = SMART_NAV_INPUT_DIRECTION, SmartNavigation_AddJumpNavigationOverride
    local clear = SmartNavigation_ClearJumpNavigationOverridesInDirection
    if InCombatLockdown() or type(D) ~= "table" or type(jump) ~= "function" or type(clear) ~= "function"
        or not row.cards then return end
    -- Cards share a column when they start at the same left edge.
    local col = card:GetLeft()
    if type(col) ~= "number" then return end
    local up, down, after, mine
    for _, c in ipairs(row.cards) do
        if c == card then mine = true
        elseif c:IsShown() then
            local left = c:GetLeft()
            local same = type(left) == "number" and math.abs(left - col) < 1
            if not mine and same then up = c end
            if mine and same and not down then down = c end
            if mine and not after then after = c end
        end
    end
    down = down or after
    if up then jump(card.head, D.UP, up.head) else clear(card.head, D.UP) end
    if down then jump(card.head, D.DOWN, down.head) else clear(card.head, D.DOWN) end
end

local function makeCard(row)
    local W, C, INK = DUI.Widgets, DUI.Widgets.COLORS, DUI.Style.INK
    local card = CreateFrame("Frame", nil, row)
    card.bg = W.Round(card, "BACKGROUND")
    card.bg:SetAllPoints(card)
    W.Tint(card.bg, C.card)
    card.outline = W.Round(card, "BORDER", 0, true)
    card.outline:SetAllPoints(card)
    card.top = card:CreateTexture(nil, "BORDER", nil, 1)
    card.top:SetTexture(WHITE)
    card.top:SetHeight(1)
    card.top:SetPoint("TOPLEFT", card, "TOPLEFT", 8, 0)
    card.top:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, 0)
    W.Tint(card.top, C.cardLit)

    card.head = CreateFrame("Button", nil, card)
    card.head:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
    card.head:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, 0)
    card.head:SetHeight(HEAD_H)
    card.head.hl = card.head:CreateTexture(nil, "BACKGROUND", nil, 1)
    card.head.hl:SetAllPoints(card.head)
    card.head.hl:SetColorTexture(1, 1, 1, 0.03)
    card.head.hl:Hide()
    local function lit(on) card.head.hl:SetShown(on) end
    card.head:SetScript("OnClick", function() Notes.Toggle(card.version) end)
    card.head:SetScript("OnEnter", function() lit(true) end)
    card.head:SetScript("OnLeave", function() lit(card.head.padOn == true) end)
    -- On a controller the D-pad lights the title as a hover does, A opens it.
    card.head.OnSmartNavSelect = function()
        card.head.padOn = true
        lit(true)
        Notes.PadAim(card)
    end
    card.head.OnSmartNavDeselect = function() card.head.padOn = nil; lit(card.head:IsMouseOver()) end
    card.head.OnSmartNavClick = function() Notes.Toggle(card.version) end
    card.title = W.Font(card.head, DUI.Style.FONT, SIZE.head, INK.TITLE)
    card.title:SetPoint("LEFT", card.head, "LEFT", PAD, 0)
    card.date = W.Font(card.head, DUI.Style.FONT, SIZE.small, INK.OFF, "RIGHT")
    card.date:SetPoint("RIGHT", card.head, "RIGHT", -PAD, 0)
    card.title:SetPoint("RIGHT", card.date, "LEFT", -PART_GAP, 0)
    card.summary = W.Font(card, DUI.Style.FONT, SIZE.body, INK.LABEL)
    card.summary:SetWordWrap(true)
    card.summary:SetJustifyV("TOP")
    card.summary.english = true -- notes stay in English (they're posted to Discord too)
    card.lines, card.games = {}, {}
    return card
end

-- Lays one note line at `y` px down a card `width` wide; returns its height.
local function drawLine(card, line, kind, note, y, width)
    line.tag.Set(kind)
    setFont(line.area, SIZE.small)
    setFont(line.text, SIZE.body)
    line.area:SetText(note[1])
    line.text:SetText(note[2])
    local tagW = line.tag:GetWidth()
    local inner = width - 2 * PAD
    local stacked = inner - tagW - AREA_W - 2 * PART_GAP < TEXT_MIN
    local left, leftH
    line.tag:ClearAllPoints()
    line.tag:SetPoint("TOPLEFT", line, "TOPLEFT", PAD, -LINE_PAD)
    line.area:ClearAllPoints()
    if stacked then
        line.area:SetPoint("TOPLEFT", line.tag, "BOTTOMLEFT", 0, -AREA_UNDER)
        left = math.max(tagW, AREA_W)
        leftH = TAG_H + AREA_UNDER + SIZE.small + 2
    else
        line.area:SetPoint("TOPLEFT", line.tag, "TOPRIGHT", PART_GAP, -AREA_DROP)
        left = tagW + PART_GAP + AREA_W
        leftH = TAG_H
    end
    local textW = math.max(1, inner - left - PART_GAP)
    line.text:ClearAllPoints()
    line.text:SetPoint("TOPLEFT", line, "TOPLEFT", PAD + left + PART_GAP, -LINE_PAD - AREA_DROP)
    line.text:SetHeight(0)
    line.text:SetWidth(textW)
    local h = textHeight(line.text, textW, TEXT_LINE)
    line.text:SetHeight(h)
    local total = math.max(LINE_MIN, LINE_PAD + math.max(h + AREA_DROP, leftH) + LINE_PAD)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -y)
    line:SetSize(width, total)
    line:Show()
    return total
end

-- A game's heading over its lines (the first line's own rule draws the edge under it).
local function drawGame(card, i, game, y)
    local W = DUI.Widgets
    local head = card.games[i]
    if not head then
        head = CreateFrame("Frame", nil, card)
        head:SetHeight(GAME_H)
        head.text = W.Font(head, DUI.Style.FONT, SIZE.head, game.ink)
        head.text:SetPoint("TOPLEFT", head, "TOPLEFT", PAD, -GAME_DROP)
        card.games[i] = head
    end
    setFont(head.text, SIZE.head)
    W.TextColor(head.text, game.ink)
    head.text:SetText(L[game.label])
    head:ClearAllPoints()
    head:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -y)
    head:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    head:Show()
    return GAME_H
end

-- Draws one version into its card and returns the card's height.
local function drawCard(card, v, width, lit)
    local W = DUI.Widgets
    local isOpen = Notes.IsOpen(v.version)
    card.version = v.version
    card.lit = lit or nil
    if lit then W.TintDaylight(card.outline, 0.9) else W.Tint(card.outline, W.COLORS.cardEdge) end
    card.top:SetShown(not lit)
    setFont(card.title, SIZE.head)
    setFont(card.date, SIZE.small)
    local coming = v.version == UNRELEASED
    card.title:SetText(coming and L["Coming next"] or ("DaylightUI " .. v.version))
    card.title.english = not coming or nil -- a version's name isn't translated
    card.date:SetText(v.date or "")
    local y, used, heads = HEAD_H, 0, 0
    local summary = isOpen and not coming and v.summary
    card.summary:SetShown(summary and true or false)
    if summary then
        setFont(card.summary, SIZE.body)
        card.summary:ClearAllPoints()
        card.summary:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -(y + SUMMARY_TOP))
        card.summary:SetHeight(0)
        card.summary:SetWidth(width - 2 * PAD)
        card.summary:SetText(summary)
        local h = textHeight(card.summary, width - 2 * PAD, TEXT_LINE)
        card.summary:SetHeight(h)
        y = y + SUMMARY_TOP + h + SUMMARY_UNDER
    end
    if isOpen then
        for _, part in ipairs(Notes.Parts(v)) do
            if part.game then
                heads = heads + 1
                y = y + drawGame(card, heads, part.game, y)
            end
            for _, item in ipairs(part.lines) do
                used = used + 1
                local line = card.lines[used] or makeLine(card)
                card.lines[used] = line
                y = y + drawLine(card, line, item[1], item[2], y, width)
            end
        end
    end
    for i = heads + 1, #card.games do card.games[i]:Hide() end
    for i = used + 1, #card.lines do card.lines[i]:Hide() end
    local h = isOpen and math.max(y, HEAD_H) or HEAD_H
    card:SetHeight(h)
    return h
end

local function rowWidth(row)
    local w = row:GetWidth()
    if type(w) ~= "number" or w <= 0 then
        local P = DUI.OptionsPanel
        w = (P.ContentWidth and P.ContentWidth()) or P.CONTENT_WIDTH
    end
    return w
end

local list = {
    type = "custom", label = "Patch notes",
    build = function(row)
        row.cards = {}
        Notes.row = row
        -- Each time the page opens the versions slide in, one after another,
        -- and take their columns afresh.
        row:HookScript("OnShow", function()
            row.colOf = nil
            local M = DUI.Motion
            if not M.On() then return end
            for i, card in ipairs(row.cards) do
                if card:IsShown() then M.SlideIn(card, 0, -10, M.NORMAL, math.min(i - 1, 8) * 0.03) end
            end
        end)
    end,
    update = function(row)
        -- Opening the page marks the newest notes as read.
        Notes.MarkSeen()
        local W, M = DUI.Widgets, DUI.Motion
        local width = rowWidth(row)
        local colW, cols = W.ColumnWidth(width)
        -- Cards keep their column while the count holds, so opening one only
        -- moves the cards under it.
        if row.cols ~= cols or not row.colOf then row.cols, row.colOf = cols, {} end
        local toggled = row.toggled
        row.toggled = nil
        local shown = Notes.Shown()
        local heights = {}
        for c = 1, cols do heights[c] = 0 end
        for i, v in ipairs(shown) do
            local card = row.cards[i] or makeCard(row)
            row.cards[i] = card
            card:SetWidth(colW)
            card:Show()
            local h = drawCard(card, v, colW, v.version == Notes.Latest())
            local c = row.colOf[v.version]
            if not c then
                c = 1
                for k = 2, cols do
                    if heights[k] < heights[c] then c = k end
                end
                row.colOf[v.version] = c
            end
            local was = card.y
            card.y = heights[c]
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", row, "TOPLEFT", (c - 1) * (colW + W.CARD_GAP), -card.y)
            heights[c] = heights[c] + h + W.CARD_GAP
            -- A card opened or closed by a click: the ones under it glide to
            -- their new spot and its own lines fade in.
            if toggled then
                if was and was ~= card.y then M.Glide(card, 0, card.y - was, M.FAST) end
                if v.version == toggled then
                    for _, line in ipairs(card.lines) do
                        if line:IsShown() then M.Fade(line, 0, 1, M.FAST) end
                    end
                    for _, head in ipairs(card.games) do
                        if head:IsShown() then M.Fade(head, 0, 1, M.FAST) end
                    end
                end
            end
        end
        for i = #shown + 1, #row.cards do row.cards[i]:Hide() end
        local tallest = 0
        for c = 1, cols do tallest = math.max(tallest, heights[c]) end
        row.total = math.max(1, tallest - W.CARD_GAP)
    end,
    height = function(row) return row.total or 1 end,
}

DUI.Options.RegisterSection(Notes.SECTION, "Patch Notes", 1000).badge = Notes.IsNew   -- drawn through Options.Text
DUI.Options.RegisterPage({
    id = "patchnotes", section = Notes.SECTION, label = "Patch notes",
    scope = "general", defaults = DUI.DB.GENERAL_DEFAULTS,
    desc = "What changed in each version. Click a version to open or close it.",
    groups = { { label = "Patch notes", bare = true, items = { list } } },
})

DUI.RegisterCommand("notes", function() DUI.OptionsPanel.Show("patchnotes") end, function() return L["/dui notes - what's new"] end)
