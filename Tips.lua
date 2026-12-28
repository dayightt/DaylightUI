local _, DUI = ...
local Style = DUI.Style
local L = DUI.L

-- One look for every tooltip, both Daylight UI's own and the game's that get
-- repainted (Tooltip module's Tip.PaintSpell):
--   title    INK.TITLE white, or the thing's own color (quality, quest
--            difficulty, class): Tips.Title(text, r, g, b)
--   sub      INK.LABEL tan, the short line under a title (level, zone,
--            "Channeled", cast time, range)
--   line     label INK.TEXT, value INK.VALUE or colored by meaning
--   text     INK.TEXT soft white, for sentences and descriptions
--   hint     the click ("Click:") in the accent, what it does in INK.TEXT
--   numbers  in a sentence, by meaning (Tips.Numbers): heal GOOD, damage
--            DAMAGE, mana/rage/energy their power color, else the accent
-- Nothing else picks its own color. The accent is read at flush and is one
-- color for every row (for a gradient accent, its middle; sweeping it down
-- the rows looked like a rainbow).
-- Usage: Tips.Clear(), add rows, Tips.Flush(tooltip), then Show.
local Tips = {}
DUI.Tips = Tips

local INK = Style.INK
Tips.TITLE = INK.TITLE -- title, white
Tips.VALUE = INK.VALUE -- a number or a name, white
Tips.TEXT = INK.TEXT -- a sentence, a line's label, what a click does: soft white
Tips.LABEL = INK.LABEL -- a sub line or short line, tan
Tips.GOOD = INK.GOOD     -- done, whole
Tips.WARN = INK.WARN -- in progress, running low
Tips.BAD = INK.BAD -- not started, nearly out
Tips.MONEY = INK.MONEY   -- gold
Tips.HINT = 0.8 -- a hint ("Click: ..."), the accent slightly dimmed

local rows = {}
local ACCENT = { person = true, hint = true } -- rows that take an accent color
local function add(r) rows[#rows + 1] = r end

-- Drops rows left over from a build that errored halfway.
function Tips.Clear() wipe(rows) end
-- White, or a color that means something (a quest's difficulty).
function Tips.Title(text, r, g, b) add({ "title", text, type(r) == "number" and { r, g, b } or nil }) end
-- A short line under the title (level and zone), as a label.
function Tips.Sub(text) add({ "sub", text }) end
-- A soft white label with a white value (or color, a table, by meaning).
function Tips.Line(label, value, color) add({ "line", label, value or "", color or Tips.VALUE }) end
-- Someone in their class color (color), with where they are in the accent.
function Tips.Person(name, where, color) add({ "person", name, where or "", color or Tips.VALUE }) end
-- A wrapped sentence in soft white (or color, one that means something).
function Tips.Text(text, color) add({ "text", text, color or Tips.TEXT }) end
-- One click and what it does.
function Tips.Hint(text) add({ "hint", text }) end
function Tips.Gap() add({ "gap" }) end

-- The game's own tooltip colors by meaning: "yellow" (a spell's description),
-- "white" (cost, cast time, range...), "red" (an unmet requirement), nil for
-- a color of the thing's own (a quality) or none.
Tips.SHORT_LINE = 30 -- longer than this reads as a sentence, not a cast time or range
function Tips.GameColor(r, g, b)
    if type(r) ~= "number" or DUI.IsSecret(r) then return nil end
    if r > 0.9 and g > 0.7 and g < 0.9 and b < 0.2 then return "yellow" end
    if r > 0.95 and g > 0.95 and b > 0.95 then return "white" end
    if r > 0.9 and g < 0.3 and b < 0.3 then return "red" end
end

-- Whether a line is the game's "Requires ..." line for a stance, form or
-- equipped weapon ("Requires Battle Stance, Berserker Stance"). It is a label
-- however many stances it names, not a sentence. The game's own formats as
-- whole-line patterns, made once (English when the client has none, as in
-- the tests).
local requires
function Tips.Requires(text)
    if type(text) ~= "string" or DUI.IsSecret(text) then return false end
    if not requires then
        requires = {}
        for _, fmt in ipairs({ SPELL_REQUIRED_FORM or "Requires %s", SPELL_EQUIPPED_ITEM or "Requires %s" }) do
            requires[#requires + 1] = "^" .. DUI.GamePattern(fmt) .. "$"
        end
    end
    for _, pat in ipairs(requires) do
        if text:find(pat) then return true end
    end
    return false
end

-- Whether a white line is a label (a cast time, range or requirement), not a
-- sentence (an aura's).
function Tips.IsLabel(text)
    return #text <= Tips.SHORT_LINE or Tips.Requires(text)
end

-- One side of a game tooltip line, repainted to Daylight UI's rules (Tip.PaintSpell
-- does the same for the game's lines). The yellow description becomes a
-- sentence with colored numbers, a white cost takes its power color, other
-- short white lines and requirements become labels (other long ones
-- sentences), red becomes BAD, and a line with its own color codes or color
-- is left alone. Returns text, color.
function Tips.GameSide(text, c)
    if type(text) ~= "string" or text == "" then return text, Tips.TEXT end
    local r, g, b
    if type(c) == "table" and not DUI.IsSecret(c) then r, g, b = c.r or c[1], c.g or c[2], c.b or c[3] end
    local kind = Tips.GameColor(r, g, b)
    if text:find("|[cC]") then return text, kind and Tips.TEXT or { r, g, b } end
    if kind == "yellow" then return Tips.Numbers(text), Tips.TEXT end
    if kind == "red" then return text, Tips.BAD end
    if kind == "white" then
        local power = text:find("%d") and Tips.PowerIn(text)
        if power then return text, { Style.PowerColor(power) } end
        return Tips.Numbers(text), Tips.IsLabel(text) and Tips.LABEL or Tips.TEXT
    end
    if type(r) == "number" then return text, { r, g, b } end
    return Tips.Numbers(text), Tips.TEXT
end

-- A line of the game's tooltip data (C_TooltipInfo leftText/leftColor,
-- rightText/rightColor), painted by Tips.GameSide. Plain text only.
function Tips.GameLine(left, lc, right, rc)
    local lt, lcol = Tips.GameSide(left, lc)
    if type(right) == "string" and right ~= "" then
        local rt, rcol = Tips.GameSide(right, rc)
        add({ "pair", lt or "", rt, lcol, rcol })
    else
        add({ "text", lt or "", lcol })
    end
end

local function mix(a, b, f)
    return { a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f }
end

-- Progress have/need as a color: red at none, amber from halfway on (leaning
-- only slightly green), green when done. VALUE when there's nothing to count.
function Tips.Progress(have, need)
    if type(have) ~= "number" or type(need) ~= "number" or need <= 0 then return Tips.VALUE end
    local f = math.max(0, math.min(1, have / need))
    if f >= 1 then return Tips.GOOD end
    if f < 0.5 then return mix(Tips.BAD, Tips.WARN, f / 0.5) end
    return mix(Tips.WARN, Tips.GOOD, (f - 0.5) / 0.5 * 0.6)
end

-- Durability (percent) as a color: green when whole, amber by WEAR_WARN, red
-- at WEAR_BAD and under, blended in between so a glance reads how worn it is.
Tips.WEAR_WARN, Tips.WEAR_BAD = 50, 20
function Tips.Wear(pct)
    if pct >= 100 then return Tips.GOOD end
    if pct <= Tips.WEAR_BAD then return Tips.BAD end
    if pct >= Tips.WEAR_WARN then return mix(Tips.WARN, Tips.GOOD, (pct - Tips.WEAR_WARN) / (100 - Tips.WEAR_WARN)) end
    return mix(Tips.BAD, Tips.WARN, (pct - Tips.WEAR_BAD) / (Tips.WEAR_WARN - Tips.WEAR_BAD))
end

-- Adds the rows to tip (GameTooltip by default) and empties the list.
-- opts.sweep = "daylight" uses the Daylight sweep whatever the accent (for the
-- options window, which always uses it).
function Tips.Flush(tip, opts)
    tip = tip or GameTooltip
    if not tip then wipe(rows) return end
    local daylight = type(opts) == "table" and opts.sweep == "daylight"
    local n, i = 0, 0
    for _, r in ipairs(rows) do
        if ACCENT[r[1]] then n = n + 1 end
    end
    for _, r in ipairs(rows) do
        local kind = r[1]
        if kind == "title" then
            local c = r[3] or Tips.TITLE
            tip:AddLine(r[2], c[1], c[2], c[3])
        elseif kind == "gap" then
            tip:AddLine(" ")
        elseif kind == "sub" then
            local L = Tips.LABEL
            tip:AddLine(r[2], L[1], L[2], L[3])
        elseif kind == "line" then
            local c, t = r[4], Tips.TEXT
            tip:AddDoubleLine(r[2], r[3], t[1], t[2], t[3], c[1], c[2], c[3])
        elseif kind == "text" then
            local c = r[3]
            tip:AddLine(r[2], c[1], c[2], c[3], true)
        elseif kind == "pair" then
            local a, b = r[4], r[5]
            tip:AddDoubleLine(r[2], r[3], a[1], a[2], a[3], b[1], b[2], b[3])
        else
            i = i + 1
            local t = nil -- one accent color for every row; sweeping it down the rows looked like a rainbow
            local ar, ag, ab
            if daylight then ar, ag, ab = Style.SweepAt(t) else ar, ag, ab = Style.AccentAt(t) end
            local c = r[4]
            if kind == "hint" then
                -- the click in the accent and what it does in calm text, so they read apart
                local key, what = r[2]:match("^(.-:)(%s.*)$")
                local L = Tips.TEXT
                if key then
                    tip:AddLine(DUI.Win.Parts.Hex({ ar, ag, ab }) .. key .. "|r" .. what, L[1], L[2], L[3])
                else
                    tip:AddLine(r[2], ar * Tips.HINT, ag * Tips.HINT, ab * Tips.HINT)
                end
            else
                tip:AddDoubleLine(r[2], r[3], c[1], c[2], c[3], ar, ag, ab)
            end
        end
    end
    wipe(rows)
end

-- Numbers in a sentence (spell descriptions, stat tooltips)

-- Each number in a sentence is colored by what it is: heals green (INK.GOOD),
-- damage soft red (INK.DAMAGE), mana/rage/energy in their power color, and
-- anything else in the accent (Style.Pop, read now). The kind comes from the
-- surrounding words, lowercased, in the client's language with English as the
-- fallback; a miss just stays the accent. A heal word must be in the gap
-- before the number, a damage word in the gap after, and a power word must be
-- the very next word. Linked numbers ("120 to 145") share one kind.
Tips.WORDS = {
    enUS = { heal = { "heal", "restor" }, damage = { "damage" }, link = { "to", "-" } },
    deDE = { heal = { "heil", "stellt" }, damage = { "schaden" }, link = { "bis", "-" } },
    frFR = { heal = { "soign", "rend" }, damage = { "dégâts" }, link = { "à", "-" } },
    esES = { heal = { "sana", "restaura" }, damage = { "daño" }, link = { "a", "-" } },
}
Tips.POWERS = { MANA = "MANA", RAGE = "RAGE", ENERGY = "ENERGY", FOCUS = "FOCUS" } -- the game's word globals -> power token

local function words()
    return Tips.WORDS[DUI.CLIENT_LOCALE] or Tips.WORDS.enUS
end
local function has(s, list)
    for _, w in ipairs(list) do if s:find(w, 1, true) then return true end end
end
-- The power a gap names (using the game's own word, so any language), or nil.
local function powerIn(s)
    for global, token in pairs(Tips.POWERS) do
        local w = _G[global]
        if type(w) == "string" and w ~= "" and s:find(string.lower(w), 1, true) then return token end
    end
end
-- Retail's other powers. Their words mean other things too (Fury, Essence), so
-- one counts only right after its number.
Tips.POWERS_AFTER = DUI.ForGame({}, { RUNIC_POWER = "RUNIC_POWER", HOLY_POWER = "HOLY_POWER", CHI = "CHI", FURY = "FURY",
    INSANITY = "INSANITY", MAELSTROM_POWER = "MAELSTROM", LUNAR_POWER = "LUNAR_POWER" })
local function powerFirst(s)
    s = s:gsub("^%s+", "")
    for global, token in pairs(Tips.POWERS_AFTER) do
        local w = _G[global]
        if type(w) == "string" and w ~= "" and s:sub(1, #w) == string.lower(w) and not s:sub(#w + 1):find("^%w") then return token end
    end
end
Tips.PowerIn = function(s)
    if type(s) ~= "string" then return nil end
    s = string.lower(s)
    return powerIn(s) or powerFirst(s:match("%d(%s.*)$") or "")
end

-- The color for a number of this kind (nil kind means `other`, else the accent).
function Tips.NumberColor(kind, other)
    if kind == "heal" then return INK.GOOD end
    if kind == "damage" then return INK.DAMAGE end
    if type(kind) == "string" and kind ~= "" then return { Style.PowerColor(kind) } end
    return other or { Style.Pop() }
end

-- The spans of the game's escape codes that carry digits of their own: the
-- plural and grammar codes (|4hour:hrs;), textures, atlases, links and key
-- names. A color code put inside one breaks it, so numbers there stay as they are.
local CODES = { "|%d[^;]*;", "|T.-|t", "|A.-|a", "|H.-|h", "|K.-|k" }
function Tips.CodeSpans(text)
    local spans
    if text:find("|", 1, true) then
        for _, p in ipairs(CODES) do
            local from = 1
            while true do
                local a, b = text:find(p, from)
                if not a then break end
                spans = spans or {}
                spans[#spans + 1] = { a, b }
                from = b + 1
            end
        end
    end
    return function(at)
        if spans then for _, s in ipairs(spans) do if at >= s[1] and at <= s[2] then return true end end end
        return false
    end
end

-- Tooltips refill several times a second and repaint the same sentences, so
-- each sentence's colored copy is kept with what its colors came from: the
-- other color, the accent and the softening the power colors use. A copy made
-- from anything else is made again. Capped, since sentences come and go.
Tips.NUMBERS_KEEP = 512
local numbersKept, numbersCount = {}, 0

local function rgbOf(c)
    if type(c) ~= "table" then return false, false, false end
    return c[1], c[2], c[3]
end

local numbersBuild
-- Returns text with its numbers colored. Only standalone numbers, and only on
-- a line without its own color codes (a |r would end that color early). Plain
-- strings only, never a secret. other: the color for a number that is none of
-- those (a spell card gives its school's), else the accent.
function Tips.Numbers(text, other)
    if type(text) ~= "string" or DUI.IsSecret(text) then return text end
    -- Converted first, so the kept copies below are of the text as shown.
    text = DUI.Distance.Convert(text)
    if text:find("|[cC]") then return text end
    local or_, og, ob = rgbOf(other)
    local pr, pg, pb = Style.Pop()
    local gen = DUI.DB.General()
    local soft, bright = gen and gen.softness, gen and gen.brightness
    -- The client's language and its words never change in a session; they're
    -- checked so a copy can't outlive them anyway.
    local loc, dmg, mana = DUI.CLIENT_LOCALE, _G.DAMAGE, _G.MANA
    local kept = numbersKept[text]
    if kept and kept.or_ == or_ and kept.og == og and kept.ob == ob and kept.pr == pr and kept.pg == pg
        and kept.pb == pb and kept.soft == soft and kept.bright == bright
        and kept.loc == loc and kept.dmg == dmg and kept.mana == mana then
        return kept.out
    end
    local out = numbersBuild(text, other)
    if not kept then
        if numbersCount >= Tips.NUMBERS_KEEP then numbersKept, numbersCount = {}, 0 end
        kept = {}
        numbersKept[text] = kept
        numbersCount = numbersCount + 1
    end
    kept.or_, kept.og, kept.ob, kept.pr, kept.pg, kept.pb = or_, og, ob, pr, pg, pb
    kept.soft, kept.bright, kept.out = soft, bright, out
    kept.loc, kept.dmg, kept.mana = loc, dmg, mana
    return out
end

numbersBuild = function(text, other)
    local W = words()
    local low = string.lower(text)
    local nums = {}
    local inCode = Tips.CodeSpans(text)
    -- %f[%d], not %f[%w]: the game's text sometimes glues a number to the word
    -- before it ("inflicts32 to 35"), and that one gets its space back.
    for s, n, e in text:gmatch("()%f[%d](%d[%d,]*%.?%d*)()") do
        while n:sub(-1) == "." or n:sub(-1) == "," do n, e = n:sub(1, -2), e - 1 end -- trailing punctuation belongs to the sentence, not the number
        if not inCode(s) then
            nums[#nums + 1] = { s = s, e = e, n = n, glued = s > 1 and text:sub(s - 1, s - 1):find("%a") ~= nil }
        end
    end
    if #nums == 0 then return text end
    local dmg = W.damage
    if type(_G.DAMAGE) == "string" then dmg = { _G.DAMAGE:lower(), unpack(W.damage) } end
    for i, x in ipairs(nums) do
        local from = i > 1 and nums[i - 1].e or 1
        local to = i < #nums and nums[i + 1].s - 1 or #text
        -- gaps stop at the end of a sentence
        local before = low:sub(from, x.s - 1):match("[^%.;]*$") or ""
        local after = low:sub(x.e, to):match("^[^%.;]*") or ""
        x.gap = after
        -- a power only as the very next word ("50 Mana"). "20 health every second
        -- while you focus" is a heal, not Focus
        local nextWord = after:match("^%s*(%S+)") or ""
        if has(after, dmg) then x.kind = "damage"
        elseif powerIn(nextWord) then x.kind = powerIn(nextWord)
        elseif powerFirst(after) then x.kind = powerFirst(after)
        elseif has(before, W.heal) then x.kind = "heal" end
    end
    -- "120 to 145": a short linking word between two numbers shares the kind
    for i = 1, #nums - 1 do
        local a, b = nums[i], nums[i + 1]
        local gap = a.gap:gsub("^%s+", ""):gsub("%s+$", "")
        local linked = false
        for _, w in ipairs(W.link) do if gap == w then linked = true end end
        if linked then
            local k = a.kind or b.kind
            a.kind, b.kind = k, k
        end
    end
    local out, at = {}, 1
    for _, x in ipairs(nums) do
        out[#out + 1] = text:sub(at, x.s - 1)
        if x.glued then out[#out + 1] = " " end
        out[#out + 1] = DUI.Win.Parts.Hex(Tips.NumberColor(x.kind, other)) .. x.n .. "|r"
        at = x.e
    end
    out[#out + 1] = text:sub(at)
    return table.concat(out)
end

-- The game's own tooltips, by name. Never another addon's scanner (Tips.Scanner).
Tips.GAME_TOOLTIPS = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
                       "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2", "EmbeddedItemTooltip", "BuffFrameTooltip" }
local GAME_TIP = {}
for _, n in ipairs(Tips.GAME_TOOLTIPS) do GAME_TIP[n] = true end

-- Another addon's hidden tooltip, filled only to read an item's or spell's
-- lines (Pawn, stat weight and price addons): owned with ANCHOR_NONE and never
-- placed, so nobody can see it. Its lines must stay exactly as the game wrote
-- them, or that addon reads shortened stats as no stats at all. The game's own
-- tooltips are never scanners, even between an ANCHOR_NONE owner and their point.
function Tips.Scanner(tip)
    if type(tip) ~= "table" or not (tip.GetAnchorType and tip.GetNumPoints) then return false end
    local name = tip.GetName and tip:GetName()
    if type(name) == "string" and GAME_TIP[name] then return false end
    local anchor = tip:GetAnchorType()
    if DUI.IsSecret(anchor) or anchor ~= "ANCHOR_NONE" then return false end
    local points = tip:GetNumPoints()
    return not DUI.IsSecret(points) and points == 0
end

-- The one way Daylight UI hooks a tooltip as the game fills it: fn(tip, data)
-- runs after the game's lines for that data type ("Item", "Unit", "Spell"...,
-- or "All"), or before them with before = true, and never on another addon's
-- hidden scanner. Returns true once hooked; false when the client has no such
-- type, so a caller can try again later.
function Tips.OnFill(kind, fn, before)
    local TDP = TooltipDataProcessor
    if type(TDP) ~= "table" then return false end
    local add = before and TDP.AddTooltipPreCall or TDP.AddTooltipPostCall
    local key
    if kind == "All" then
        key = TDP.AllTypes
    else
        local types = Enum and Enum.TooltipDataType
        key = type(types) == "table" and types[kind] or nil
    end
    if type(add) ~= "function" or key == nil then return false end
    add(key, function(tip, data)
        if not Tips.Scanner(tip) then fn(tip, data) end
    end)
    return true
end

-- The same for one kind of line in the game's data ("ItemLevel", "None" for a
-- plain one): fn(tip, line) runs after the game draws it. With before = true it
-- runs first, and returning true keeps the line off the tooltip.
function Tips.OnLine(kind, fn, before)
    local TDP = TooltipDataProcessor
    local types = Enum and Enum.TooltipDataLineType
    local key = type(types) == "table" and types[kind] or nil
    if type(TDP) ~= "table" or key == nil then return false end
    local add = before and TDP.AddLinePreCall or TDP.AddLinePostCall
    if type(add) ~= "function" then return false end
    add(key, function(tip, line)
        if not Tips.Scanner(tip) then return fn(tip, line) end
    end)
    return true
end

-- Distances

-- General `distance`: "yards", the game's own unit, or "meters". Every distance
-- Daylight UI writes goes through here, and so does the game's text it repaints
-- (a spell's "30 yd range", "within 8 yards" in a description).
local Distance = {}
DUI.Distance = Distance
Distance.PER_YARD = 0.9144

function Distance.Meters()
    local g = DUI.DB and DUI.DB.General and DUI.DB.General()
    return type(g) == "table" and g.distance == "meters"
end

-- Whole from 10 up, else one decimal without a trailing ".0" (5 yd is 4.6 m).
-- whole: always whole, for a distance read live that would flicker.
local function written(v, whole)
    if whole or v >= 10 then return tostring(math.floor(v + 0.5)) end
    return (string.format("%.1f", v):gsub("%.0$", ""))
end
local function digits(n) return tonumber((n:gsub(",", ""))) end
local function converted(n)
    local v = digits(n)
    return v and written(v * Distance.PER_YARD) or n
end

-- A distance given in yards (a number, or the game's text for one: "30",
-- "8-35") with its unit: "30 yd", or "27 m".
function Distance.Short(yards, whole)
    if Distance.Meters() then
        local s
        if type(yards) == "number" then s = written(yards * Distance.PER_YARD, whole)
        else s = (tostring(yards):gsub("%d[%d,]*%.?%d*", converted)) end
        return string.format(L["%s m"], s)
    end
    if type(yards) == "number" then yards = written(yards, whole) end
    return string.format(L["%s yd"], yards)
end

-- The game's words for a yard, longest first so "yards" isn't read as "yard",
-- each with what it becomes. Only English for now: the other clients' words
-- for it aren't known here, and their text is left as the game wrote it.
Distance.WORDS = {
    enUS = { { "yards", "meters" }, { "yard", "meters" }, { "yds", "m" }, { "yd", "m" } },
}
Distance.WORDS.enGB = Distance.WORDS.enUS

-- The game's text with each distance in yards rewritten in meters, when the
-- player picked meters ("8-35 yd range" -> "7.3-32 m range"). Plain strings
-- only; anything else comes back as it was.
local NUM = "%d[%d,]*%.?%d*"
function Distance.Convert(text)
    if type(text) ~= "string" or DUI.IsSecret(text) or not Distance.Meters() then return text end
    local list = Distance.WORDS[DUI.CLIENT_LOCALE]
    if not list then return text end
    local low
    for _, w in ipairs(list) do
        low = low or string.lower(text)
        if low:find(w[1], 1, true) then
            local word, to = w[1], w[2]
            local function one(n, gap)
                local s = converted(n)
                return s .. gap .. ((to == "meters" and s == "1") and "meter" or to)
            end
            -- Matched on the word in any case, so "Yards" at a sentence's start counts too.
            local ci = word:gsub("%a", function(c) return "[" .. c:lower() .. c:upper() .. "]" end)
            text = text:gsub("%f[%w](" .. NUM .. ")(%s*%-%s*)(" .. NUM .. ")(%s?)" .. ci .. "%f[%A]",
                function(a, dash, b, gap) return converted(a) .. dash .. one(b, gap) end)
            text = text:gsub("%f[%w](" .. NUM .. ")(%s?)" .. ci .. "%f[%A]", one)
            low = nil
        end
    end
    return text
end

-- A distance read live, written the way the game's own quest marker writes it
-- ("120 yds"), or in meters: whole, shortened from 1000 up.
function Distance.Live(yards)
    local meters = Distance.Meters()
    local n = math.floor((meters and yards * Distance.PER_YARD or yards) + 0.5)
    local s = (n >= 1000 and type(AbbreviateNumbers) == "function") and AbbreviateNumbers(n) or tostring(n)
    if meters then return string.format(L["%s m"], s) end
    local fmt = _G.IN_GAME_NAVIGATION_RANGE
    return type(fmt) == "string" and string.format(fmt, s) or s
end
