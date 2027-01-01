-- The one place that decides how DaylightUI looks. Modules ask for shells,
-- bars, text and colors here and never pick textures or colors themselves,
-- so a change to the look reaches everything at once.

local _, DUI = ...

local Style = {}
DUI.Style = Style

local WHITE = "Interface\\Buttons\\WHITE8x8"
local CORNER = DUI.MEDIA .. "corner.png"
local SHADOW = DUI.MEDIA .. "shadow.png"
-- Round shadow corners with the solid core at 0.3 .. 0.9 of the piece. The
-- one nearest curve / (curve + shadow) fades exactly like the edges (a fixed
-- core left a darker blob past a small curve on action buttons).
local SHADOW_ROUND = {}
for k = 3, 9 do SHADOW_ROUND[k] = DUI.MEDIA .. "shadow-round-" .. k .. ".png" end
local function shadowRound(R, S)
    local k = math.floor(10 * R / (R + S) + 0.5)
    return SHADOW_ROUND[math.max(3, math.min(9, k))]
end
-- The border glow's halo: the same shapes with a soft bell-curve falloff. Its
-- reach is often many times the border, so cores go down to none, and a square
-- corner takes the one that matches too (border / (border + reach)): a core
-- any bigger would show as a bright spot past the corner.
local HALO_ROUND = {}
for k = 0, 9 do HALO_ROUND[k] = DUI.MEDIA .. "halo-round-" .. k .. ".png" end
local function haloRound(R, S)
    local k = math.floor(10 * R / (R + S) + 0.5)
    return HALO_ROUND[math.max(0, math.min(9, k))]
end
local FILLET = DUI.MEDIA .. "fillet.png"
local SLANT_MASK = { right = DUI.MEDIA .. "mask-slant-r.png", left = DUI.MEDIA .. "mask-slant-l.png" }
-- The other side of the same lines: keeps what lies past a line toward the edge.
local TRAIL_MASK = { right = DUI.MEDIA .. "mask-trail-r.png", left = DUI.MEDIA .. "mask-trail-l.png" }
-- Crisp, square-tipped versions, used for every angled end and fill edge now.
-- The soft ones' fade is a sixteenth of the image, so stretched over a cut it
-- smeared into a haze several pixels wide.
local SLANT_SHARP = { right = DUI.MEDIA .. "mask-slant-r-sharp.png", left = DUI.MEDIA .. "mask-slant-l-sharp.png" }
local TRAIL_SHARP = { right = DUI.MEDIA .. "mask-trail-r-sharp.png", left = DUI.MEDIA .. "mask-trail-l-sharp.png" }
-- The crisp cut also comes at smaller sizes. A mask's fade is a share of the
-- image, so the image is picked by how many screen pixels it is drawn over:
-- one texel to a pixel keeps the edge about a pixel soft at any bar size,
-- where the soft masks smeared it over several on a normal health bar.
local CRISP_SIZES = { 16, 32, 64, 128 } -- and 256, the "-sharp" images
local CRISP = {}
for _, n in ipairs(CRISP_SIZES) do
    CRISP[n] = {}
    for _, kind in ipairs({ "slant", "trail" }) do
        CRISP[n][kind] = {
            right = DUI.MEDIA .. "mask-" .. kind .. "-r-sharp-" .. n .. ".png",
            left = DUI.MEDIA .. "mask-" .. kind .. "-l-sharp-" .. n .. ".png",
        }
    end
end
CRISP[256] = { slant = SLANT_SHARP, trail = TRAIL_SHARP }
-- The image size nearest (by ratio) to a mask drawn wide pixels across.
local function crispSize(pixels)
    for _, n in ipairs(CRISP_SIZES) do
        if pixels < n * 1.4142 then return n end
    end
    return 256
end
-- An end leaning under (its bottom corner sticks out, not its top) is the
-- other end's cut turned around, so its masks are the same images swapped:
-- its cut is the other end's trail and vice versa.
-- sharp: false (the soft image), true (the 256 crisp one) or an image size.
local function slantImage(trail, end_, under, sharp)
    local other = end_ == "left" and "right" or "left"
    if under then trail, end_ = not trail, other end
    if type(sharp) == "number" then return CRISP[sharp][trail and "trail" or "slant"][end_] end
    if trail then return (sharp and TRAIL_SHARP or TRAIL_MASK)[end_] end
    return (sharp and SLANT_SHARP or SLANT_MASK)[end_]
end
-- The crisp size for a bar's angled fill edge: its mask is 4x the cut wide.
local function fillEdgeSize(frame, cut)
    return crispSize(4 * cut / DUI.Pixel.Px(frame, 1))
end
-- The mask image for an end's cut (trail: the far side of the line), for
-- pieces that mask by hand (a heal's wedge under the fill's angled edge).
-- With the fill's cut and bar it matches the fill's own crisp edge.
function Style.SlantImage(trail, end_, under, cut, bar)
    local sharp = false
    if cut and cut > 0 and bar then sharp = fillEdgeSize(bar, cut) end
    return slantImage(trail, end_, under == true, sharp)
end
-- An end leans under when the slant's under is that end or "both" (a
-- trapezoid wider at the bottom).
local function leans(under, end_) return under ~= nil and (under == end_ or under == "both") end

-- Bar ends. Each end of a bar is set on its own: straight, or angled with its
-- top corner out (the usual way) or flipped, its bottom corner out. Settings
-- keep two switches per end (angled, flipped). Style.EndsOf turns the four
-- into Style.Slant's side and under.
function Style.EndsOf(leftOn, leftFlip, rightOn, rightFlip)
    leftOn, rightOn = leftOn == true, rightOn == true
    local side = leftOn and rightOn and "both" or rightOn and "right" or leftOn and "left" or nil
    local r, l = rightOn and rightFlip == true, leftOn and leftFlip == true
    return side, r and l and "both" or r and "right" or l and "left" or nil
end

-- What a player picks for an end: "straight", "slash" (/) or "backslash" (\).
-- On the right end / is the usual angle, on the left end \ is.
local USUAL_GLYPH = { right = "slash", left = "backslash" }
function Style.EndGlyph(end_, on, flip)
    if on ~= true then return "straight" end
    local usual = USUAL_GLYPH[end_] or "slash"
    if flip == true then return usual == "slash" and "backslash" or "slash" end
    return usual
end

-- The two switches behind a picked glyph: angled, flipped.
function Style.EndFromGlyph(end_, glyph)
    if glyph ~= "slash" and glyph ~= "backslash" then return false, false end
    return true, glyph ~= (USUAL_GLYPH[end_] or "slash")
end

-- A slant continuing another frame's line (ref) can start one end's line
-- lower down: ref.drop (a number, or { left = n, right = n }) is how far below
-- ref.frame's top that end's line begins, with the same slope. A bar hung
-- under a flipped end uses it, so its edge leans back from the frame's bottom
-- corner instead of running on past it.
local function dropOf(ref, end_)
    local d = ref and ref.drop
    if type(d) == "table" then d = d[end_] end
    return (type(d) == "number" and d > 0) and d or 0
end
-- Bar textures: a soft-edged fill over a brushed backing texture.
Style.BAR = {
    fill = DUI.MEDIA .. "bar-plain.tga",
    -- Same top-to-bottom shading but none at the ends, for fills that start
    -- partway along another bar (heal prediction).
    seamless = DUI.MEDIA .. "bar-seamless.tga",
    back = DUI.MEDIA .. "bar-back.tga",
}
Style.BAR_BACK_ALPHA = 0.8
Style.BAR_BACK_DIM = 0.4
Style.SEPARATOR_PX = 2
Style.TEXT_SHADOW = { 1, -1, 0.6 } -- x, y offset and alpha of the text drop shadow
-- Every square icon's crop. The game's art has a rim, so 8% is cut off each side.
Style.ICON_CROP = { 0.08, 0.92, 0.08, 0.92 }
function Style.CropIcon(tex)
    local c = Style.ICON_CROP
    tex:SetTexCoord(c[1], c[2], c[3], c[4])
end

-- The client's dispel type keys ("None" is an aura with no type).
Style.DISPEL_KEYS = { "None", "Magic", "Curse", "Disease", "Poison", "Bleed", "Enrage" }

-- Registers tex on a client aura button to be tinted by the aura's dispel
-- type. The client picks it, so a secret type works. Uses Daylight UI's colors on a
-- white square via the enum style and color objects (the plain string form is
-- silently ignored by this client), else the client's own colors.
-- colorOf(key) -> { r, g, b }. opts: helpful (buffs, not debuffs),
-- withoutType (false: nothing for an aura with no type), asset and coords
-- (another texture and its { left, right, top, bottom } crop; the client
-- ignores opacity set on a tinted texture, so a transparent tint must be in
-- the texture itself). Returns "custom", "client" or nil.
--
-- The asset and color maps passed to AddDispelTypeTexture are shared by every
-- button with the same look, since the game's color objects are heavy (each a
-- copy of ColorMixin) and thousands of aura buttons are created at login.
-- source is colorOf(key) or a table of colors (a key without one is left
-- out). like is the key that None uses instead (the halo uses Magic). A shared
-- set is never modified; other colors (a softness change) make a new one.
local dispelSets, wanted = { made = 0 }, {}
Style.DISPEL_SETS = 32 -- how many recent sets are kept; older ones are dropped when a look changes this often
local function sameCoords(a, b)
    if a == b then return true end
    if not (a and b) then return false end
    return a.left == b.left and a.right == b.right and a.top == b.top and a.bottom == b.bottom
end
local function dispelSet(source, asset, coords, like)
    local keys = Style.DISPEL_KEYS
    local n = 0
    for i, key in ipairs(keys) do
        local c
        if type(source) == "function" then c = source(key) else c = source[key] end
        local base = (i - 1) * 3
        if c then
            wanted[base + 1], wanted[base + 2], wanted[base + 3] = c[1], c[2], c[3]
        else
            wanted[base + 1], wanted[base + 2], wanted[base + 3] = false, false, false
        end
        n = base + 3
    end
    -- Compared before softening, which every button of a raid would pay for. The two
    -- General settings it depends on are part of what has to match.
    local gen, defaults = DUI.DB.General(), DUI.DB.GENERAL_DEFAULTS
    local soft, bright = gen.softness or defaults.softness, gen.brightness or defaults.brightness
    for _, set in ipairs(dispelSets) do
        if set.asset == asset and set.like == like and set.soft == soft and set.bright == bright
            and sameCoords(set.coords, coords) then
            local same = true
            for i = 1, n do
                if set.rgb[i] ~= wanted[i] then same = false break end
            end
            if same then return set.assets, set.colors, set.id end
        end
    end
    dispelSets.made = dispelSets.made + 1
    local set = { asset = asset, like = like, rgb = {}, assets = {}, colors = {},
        soft = soft, bright = bright, id = dispelSets.made,
        coords = coords and { left = coords.left, right = coords.right, top = coords.top, bottom = coords.bottom } }
    for i = 1, n do set.rgb[i] = wanted[i] end
    for i, key in ipairs(keys) do
        local base = (i - 1) * 3
        if wanted[base + 1] then
            set.assets[key] = { asset = asset, texCoords = set.coords }
            local r, g, b = Style.Soften(wanted[base + 1], wanted[base + 2], wanted[base + 3])
            set.colors[key] = CreateColor(r, g, b, 1)
        end
    end
    if like then set.assets.None, set.colors.None = set.assets[like], set.colors[like] end
    table.insert(dispelSets, 1, set)
    dispelSets[Style.DISPEL_SETS + 1] = nil
    return set.assets, set.colors, set.id
end

-- A number that changes whenever the dispel colors a button would get do: a
-- color, the softness or the brightness.
function Style.DispelStamp(colorOf)
    local _, _, id = dispelSet(colorOf, WHITE)
    return id
end

function Style.DispelEdge(btn, tex, colorOf, opts)
    opts = opts or {}
    if not btn.AddDispelTypeTexture then return nil end
    local styles = Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
    if not styles then return nil end
    local assets, colors = dispelSet(colorOf, opts.asset or WHITE, opts.coords)
    local helpful = opts.helpful == true
    if styles.CustomAsset and pcall(btn.AddDispelTypeTexture, btn, tex, { showWhenHarmful = not helpful,
        showWhenHelpful = helpful, showWithoutDispelType = opts.withoutType ~= false, style = styles.CustomAsset,
        customDispelAssetMap = assets, customDispelColorMap = colors }) then
        return "custom"
    end
    if styles.PreserveAsset and pcall(btn.AddDispelTypeTexture, btn, tex, { showWhenHarmful = not helpful,
        showWhenHelpful = helpful, showWithoutDispelType = opts.withoutType ~= false, style = styles.PreserveAsset }) then
        return "client"
    end
    return nil
end
-- The text size scale for Daylight UI's windows and panels. Pick by what the text is,
-- never a number of your own.
Style.SIZE = {
    tiny = 10, -- counts, badges, keybind text, small tags
    small = 12, -- sub lines, hints, labels, footnotes
    body = 13, -- rows, sentences, buttons, values
    head = 15, -- a card's or section's heading
    title = 18, -- a window's title
}
-- One font everywhere, picked in Appearance. The bundled fonts are all free to
-- share (Media/fonts/FONTS.txt). "Game font" is whatever the client uses, so a
-- player's own font override shows up there without Daylight UI shipping it.
-- `cyrillic` is true for a font with the Russian alphabet. A font without it
-- names the closest-looking one that has it, which draws in its place on a
-- Russian client (Style.FontEntry): its own Russian text would show blank.
local FONTS = DUI.MEDIA .. "fonts\\"
Style.FONTS = {
    expressway = { label = "Expressway", file = FONTS .. "ExpresswayFree.ttf", cyrillic = true },
    ptsans = { label = "PT Sans Narrow", file = FONTS .. "PTSansNarrow-Bold.ttf", cyrillic = true },
    archivo = { label = "Archivo Narrow", file = FONTS .. "ArchivoNarrow-Bold.ttf", cyrillic = true },
    barlow = { label = "Barlow Condensed", file = FONTS .. "BarlowCondensed-Medium.ttf", cyrillic = "expressway" },
    fira = { label = "Fira Sans", file = FONTS .. "FiraSans-Medium.ttf", cyrillic = true },
    poppins = { label = "Poppins", file = FONTS .. "Poppins-SemiBold.ttf", cyrillic = "rubik" },
    lato = { label = "Lato", file = FONTS .. "Lato-Regular.ttf", cyrillic = "fira" },
    inter = { label = "Inter", file = FONTS .. "Inter-Medium.ttf", cyrillic = true },
    atkinson = { label = "Atkinson Hyperlegible", file = FONTS .. "AtkinsonHyperlegible-Regular.ttf", cyrillic = "fira" },
    russo = { label = "Russo One", file = FONTS .. "RussoOne-Regular.ttf", cyrillic = true },
    game = { label = "Game font", game = true, cyrillic = true },
    arialn = { label = "Arial Narrow", file = "Fonts\\ARIALN.TTF", cyrillic = true },
}
-- Display fonts (tools/make_fonts.py, licenses in Media/fonts/DISPLAY-FONTS.txt).
-- Made for damage numbers but offered for all text. `display` marks those that
-- are hard to read as body text, so the options window keeps its body on
-- Expressway (Theme.BodyFont).
local DISPLAY = {
    -- comic, chunky
    { "bangers", "Bangers", "Bangers", cyrillic = "oswald" },
    { "luckiest", "Luckiest Guy", "LuckiestGuy", cyrillic = "nunito" },
    { "titan", "Titan One", "TitanOne", cyrillic = "nunito" },
    { "bowlby", "Bowlby One", "BowlbyOneSC", cyrillic = "russo" },
    { "lilita", "Lilita One", "LilitaOne", cyrillic = "nunito" },
    { "coiny", "Coiny", "Coiny", cyrillic = "nunito" },
    { "chewy", "Chewy", "Chewy", cyrillic = "nunito" },
    -- tall impact
    { "anton", "Anton", "Anton", cyrillic = "oswald" },
    { "bebas", "Bebas Neue", "BebasNeue", cyrillic = "oswald" },
    { "staatliches", "Staatliches", "Staatliches", cyrillic = "oswald" },
    { "oswald", "Oswald", "Oswald-Bold", cyrillic = true },
    { "teko", "Teko", "Teko-SemiBold", cyrillic = "oswald" },
    { "bigshoulders", "Big Shoulders", "BigShoulders-Black", cyrillic = "oswald" },
    { "passion", "Passion One", "PassionOne", cyrillic = "oswald" },
    { "squada", "Squada One", "SquadaOne", cyrillic = "oswald" },
    -- tech
    { "blackops", "Black Ops One", "BlackOpsOne", true, cyrillic = "russo" },
    { "audiowide", "Audiowide", "Audiowide", cyrillic = "russo" },
    { "orbitron", "Orbitron", "Orbitron-Black", cyrillic = "russo", noDot = true },
    { "chakra", "Chakra Petch", "ChakraPetch-Bold", cyrillic = "russo" },
    { "rubikmono", "Rubik Mono", "RubikMonoOne", true, cyrillic = true },
    -- Azeroth (none of the bundled fonts with Russian letters is close: the game's own is)
    { "cinzel", "Cinzel", "Cinzel-Black", cyrillic = "game" },
    { "metamorphous", "Metamorphous", "Metamorphous", cyrillic = "game" },
    { "pirata", "Pirata One", "PirataOne", true, cyrillic = "game" },
    { "medieval", "MedievalSharp", "MedievalSharp", true, cyrillic = "game" },
    -- fun
    { "marker", "Permanent Marker", "PermanentMarker", true, cyrillic = "nunito" },
    { "pressstart", "Press Start 2P", "PressStart2P", true, cyrillic = true },
    { "bungee", "Bungee", "Bungee", cyrillic = "russo" },
    { "righteous", "Righteous", "Righteous", cyrillic = "comfortaa" },
    { "glitch", "Rubik Glitch", "RubikGlitch", true, cyrillic = true },
    { "kanit", "Kanit Black Italic", "Kanit-BlackItalic", cyrillic = "russo" },
    { "alfaslab", "Alfa Slab One", "AlfaSlabOne", cyrillic = "russo" },
    { "changa", "Changa One", "ChangaOne", cyrillic = "russo" },
    { "archivoblack", "Archivo Black", "ArchivoBlack", cyrillic = "russo" },
    -- soft, rounded
    { "fredoka", "Fredoka", "Fredoka-SemiBold", cyrillic = "nunito" },
    { "baloo", "Baloo 2", "Baloo2-ExtraBold", cyrillic = "nunito" },
    { "nunito", "Nunito Black", "Nunito-Black", cyrillic = true },
    { "varela", "Varela Round", "VarelaRound", cyrillic = "comfortaa" },
    { "mplus", "M PLUS Rounded", "MPLUSRounded-ExtraBold", cyrillic = true },
    { "sniglet", "Sniglet", "Sniglet-ExtraBold", cyrillic = "nunito" },
    { "comfortaa", "Comfortaa", "Comfortaa-Bold", cyrillic = true },
    { "quicksand", "Quicksand", "Quicksand-Bold", cyrillic = "comfortaa" },
    { "grandstander", "Grandstander", "Grandstander-Black", cyrillic = "nunito" },
    { "rubik", "Rubik", "Rubik-Bold", cyrillic = true },
    { "mali", "Mali", "Mali-Bold", cyrillic = "comfortaa" },
    { "itim", "Itim", "Itim", cyrillic = "comfortaa" },
    { "delius", "Delius", "Delius", cyrillic = "comfortaa" },
    { "dosis", "Dosis", "Dosis-ExtraBold", cyrillic = "mplus" },
    { "gluten", "Gluten", "Gluten-SemiBold", cyrillic = "nunito" },
}
-- The setup guide's font cards: UI fonts only.
Style.FONT_PICKS = { "expressway", "ptsans", "archivo", "barlow", "fira", "poppins", "lato", "russo", "game", "arialn" }
Style.FONT_ORDER = { "expressway", "ptsans", "archivo", "barlow", "fira", "poppins", "lato", "inter", "atkinson", "russo" }
for _, d in ipairs(DISPLAY) do
    Style.FONTS[d[1]] = { label = d[2], file = FONTS .. d[3] .. ".ttf", display = d[4], cyrillic = d.cyrillic, noDot = d.noDot }
    Style.FONT_ORDER[#Style.FONT_ORDER + 1] = d[1]
end
Style.FONT_ORDER[#Style.FONT_ORDER + 1] = "game"
Style.FONT_ORDER[#Style.FONT_ORDER + 1] = "arialn"
Style.FONT = Style.FONTS.expressway.file

-- The middle dot between two words (a class and a level). A few fonts have no
-- drawing for it and show an empty box: the bundled ones marked noDot, and the
-- client's own Russian font, which has the same dot under another code. Daylight
-- UI's texts in those draw the stand-in. Any other font is taken to have the dot.
do
local DOT = "\194\183"
local BULLET = "\226\128\162"     -- U+2022, in every bundled font
local OPERATOR = "\226\136\153"   -- U+2219, the Russian font's middle dot
local NOWHERE = "\205\184"        -- U+0378, a code no font draws
local CLIENT_RUSSIAN = "frizqt___cyr.ttf"

local noDot = {}
for _, f in pairs(Style.FONTS) do
    if f.noDot then noDot[string.match(string.lower(f.file), "([^\\/]+)$")] = true end
end

-- A player can put a font of their own in the game's Fonts folder under the
-- Russian font's name, and that one may well have the dot. A missing letter is
-- as wide as any other missing one, so measuring tells them apart.
local ruler
local function drawsDot(file)
    if not ruler then
        ruler = UIParent:CreateFontString(nil, "ARTWORK")
        ruler:Hide()
    end
    if ruler:SetFont(file, 40, "") == false then return false end
    ruler:SetText(DOT)
    local dot = ruler:GetStringWidth()
    ruler:SetText(NOWHERE)
    local missing = ruler:GetStringWidth()
    if DUI.IsSecret(dot) or DUI.IsSecret(missing) or type(dot) ~= "number" or type(missing) ~= "number" then return false end
    return math.abs(dot - missing) > 0.1
end

-- What a font file draws for the middle dot, or nil when it has the dot itself.
local known = {}
function Style.DotFor(file)
    if DUI.IsSecret(file) or type(file) ~= "string" then return nil end
    local dot = known[file]
    if dot == nil then
        local name = string.match(string.lower(file), "([^\\/]+)$")
        dot = noDot[name] and BULLET or (name == CLIENT_RUSSIAN and not drawsDot(file) and OPERATOR) or false
        known[file] = dot
    end
    return dot or nil
end

function Style.HasDot(file) return Style.DotFor(file) == nil end

local own = setmetatable({}, { __mode = "k" })      -- texts Daylight UI made
local swapped = setmetatable({}, { __mode = "k" })  -- text -> { dot, words, set, format, get }

local function hasDot(words)
    return not DUI.IsSecret(words) and type(words) == "string" and words:find(DOT, 1, true) ~= nil
end

local function setText(fs, words, ...)
    local s = swapped[fs]
    s.words = nil
    if s.dot and hasDot(words) then
        s.words = words
        words = words:gsub(DOT, s.dot)
    end
    return s.set(fs, words, ...)
end

-- Its values may be secret, so only the format's own dots change.
local function setFormattedText(fs, format, ...)
    local s = swapped[fs]
    s.words = nil
    if s.dot and hasDot(format) then format = format:gsub(DOT, s.dot) end
    return s.format(fs, format, ...)
end

-- The words as they were given: code compares them and copies them to texts in other fonts.
local function getText(fs)
    local s = swapped[fs]
    if s.words then return s.words end
    return s.get(fs)
end

-- A text made here may draw the stand-in. Never one of the game's: its words
-- and its table stay untouched.
function Style.OwnDots(fs) own[fs] = true end

-- The text was emptied by SetToDefaults, not by SetText.
function Style.ForgetDots(fs)
    if swapped[fs] then swapped[fs].words = nil end
end

-- The text is about to be drawn in this file. One that never meets a font
-- without the dot keeps the client's own methods.
function Style.FollowDots(fs, file)
    if not own[fs] then return end
    local dot, s = Style.DotFor(file), swapped[fs]
    if not s then
        if not dot then return end
        s = { set = fs.SetText, format = fs.SetFormattedText, get = fs.GetText }
        swapped[fs] = s
        fs.SetText, fs.SetFormattedText, fs.GetText = setText, setFormattedText, getText
    end
    if s.dot == dot then return end
    s.dot = dot
    local words = getText(fs)
    if hasDot(words) then fs:SetText(words) end
end
end

-- Clients whose own text is in the Russian alphabet.
Style.CYRILLIC_LOCALES = { ruRU = true }

-- The font that draws a pick on this client: the pick itself, or on a Russian
-- client the one standing in for a font with no Russian letters. nil for a key
-- that isn't one of Daylight UI's fonts.
function Style.FontEntry(key)
    local f = Style.FONTS[key]
    if f and type(f.cyrillic) == "string" and type(GetLocale) == "function"
        and Style.CYRILLIC_LOCALES[GetLocale()] then
        return Style.FONTS[f.cyrillic] or f
    end
    return f
end

-- Sets Style.FONT from the Appearance setting: one of Daylight UI's, or a shared font
-- ("lsm:<name>", Daylight UI's until its addon has registered it).
-- The client's own font, even after "Use this font for the game's text" replaced it.
local function clientFont()
    return DUI.GameFonts and DUI.GameFonts.ClientFont() or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
end

-- The file for a font pick: one of Daylight UI's, a shared one (Daylight UI's until its addon
-- registers it), or the client's (Game font, or "Use my language's font").
function Style.FontFileOf(key)
    local shared = DUI.Media and DUI.Media.Fetch("font", key)
    if shared then return shared end
    local f = Style.FontEntry(key) or Style.FONTS.expressway
    return (f.game or DUI.DB.UseLocalFont()) and clientFont() or f.file
end

-- A slot's font (Media.RegisterSlot): its own pick, else the Appearance font.
function Style.FontFile(slot)
    local own = slot and DUI.Media and DUI.Media.Pick(slot)
    return own and Style.FontFileOf(own) or Style.FONT
end

function Style.PickFont()
    local on = DUI.DB.UseLocalFont()
    local client = clientFont()
    Style.FONT = Style.FontFileOf(DUI.DB.General().font)
    if DUI.Widgets then
        -- Daylight UI's text picked in a language whose letters the client's fonts lack.
        local own = DUI.OptionsTheme.LanguageFont()
        DUI.Widgets.BODY = own or (on and client) or DUI.OptionsTheme.BodyFont()
        DUI.Widgets.TITLE = own or Style.FONT
    end
end

-- A fixed dark color (a well behind an icon, a badge's ground) as it is, or in the same
-- darkness of brown while the Classic theme is on. Ask when painting.
function Style.Warm(r, g, b, a)
    if DUI.Gilt and DUI.Gilt.On() then
        local k = (r + g + b) / 3
        r, g, b = k * 1.3, k * 0.96, k * 0.74
    end
    return r, g, b, a
end

Style.BORDER = { 0.024, 0.024, 0.027 }      -- #060607
Style.BAND = { 0.10, 0.09, 0.065 } -- the heavy border's warm band
Style.BAND_LIT = { 0.2, 0.185, 0.14 } -- its lit top line
Style.HEAVY_MIN_PX = 3 -- thinner borders stay plain
Style.BACKGROUND = { 0.078, 0.078, 0.090 }  -- #141417
Style.BACKGROUND_ALPHA = 0.85

-- The border, shadow and background settings a window or panel can have of
-- its own, under the same names General keeps them by. Each such section saves
-- them in a table with `global` (true: it follows General).
Style.LOOK_KEYS = DUI.DB.LOOK_KEYS

-- A section's defaults: General's own, so switching one off changes nothing
-- until the player moves a slider. over: values this section starts with.
function Style.LookDefaults(over)
    local gd = DUI.DB.GENERAL_DEFAULTS
    local t = { global = true }
    for _, k in ipairs(Style.LOOK_KEYS) do t[k] = DUI.DB.Copy(gd[k]) end
    -- Its Border glow menu: Same as General until the player picks otherwise.
    t.glowPart = "general"
    for k, v in pairs(over or {}) do t[k] = v end
    return t
end

-- A section is named by its module's scope ("Bags": its `frameStyle` table) or
-- { scope, path } for one kept elsewhere ({ "InfoPanel", "map.frameStyle" }).
function Style.LookPath(look)
    if type(look) == "table" then return look[1], look[2] end
    if type(look) == "string" then return look, "frameStyle" end
end

local function generalLook() return DUI.DB and DUI.DB.General and DUI.DB.General() end

-- The look settings to draw a section with: its own while its global style is
-- off, else General's. nil gives General's. Read at paint time, never kept.
-- A section can start from something else than General for a value that's part
-- of its own design (the data bar has no border): its default differs from
-- General's default. On the global style it keeps that one value and takes
-- the rest from General. Worked out once per section from its defaults.
local designed, globalViews = {}, {}

-- Every section's look table seen so far ([scope][path] = true): the fixed
-- list, and meter windows the player makes as they're drawn. A change under
-- one re-lays out its shells.
local looked = {}
local function noteLook(scope, path)
    local s = looked[scope]
    if not s then s = {}; looked[scope] = s end
    s[path] = true
end
for _, b in ipairs(DUI.DB.LOOKS) do noteLook(b[1], b[2]) end
local function isLook(scope, path) return looked[scope] ~= nil and looked[scope][path] == true end

local function designOf(scope, path)
    local key = scope .. ":" .. path
    local d = designed[key]
    if d then return d end
    d = {}
    local mod = DUI:GetModule(scope)
    local defaults = mod and mod.defaults and DUI.DB.GetPath(mod.defaults, path)
    local gd = DUI.DB.GENERAL_DEFAULTS
    if type(defaults) == "table" then
        for _, k in ipairs(Style.LOOK_KEYS) do
            local v = defaults[k]
            if v ~= nil and type(v) ~= "table" and v ~= gd[k] then d[k] = v end
        end
    end
    designed[key] = d
    return d
end

function Style.LookOf(look)
    -- A table of look values with no scope (a theme card drawing a theme that
    -- isn't picked) is drawn as it is. Its accentPair, when set, stands in for
    -- the player's accent.
    if type(look) == "table" and look[1] == nil then return look end
    local scope, path = Style.LookPath(look)
    local g = generalLook()
    if not scope then return g end
    local t = DUI:Get(scope, path)
    if type(t) ~= "table" then return g end
    if not isLook(scope, path) then noteLook(scope, path) end
    if t.global == false then return t end
    local d = designOf(scope, path)
    if next(d) == nil or type(g) ~= "table" then return g end
    -- General's values with the section's own design on top, in a table kept
    -- per section and refilled on each read (no garbage while painting).
    local key = scope .. ":" .. path
    local view = globalViews[key]
    if not view then view = {}; globalViews[key] = view end
    for _, k in ipairs(Style.LOOK_KEYS) do
        local v = d[k]
        if v == nil then v = g[k] end
        view[k] = v
    end
    return view
end

-- True while a section draws with a look of its own (its global style is off).
function Style.LookOwn(look)
    local scope, path = Style.LookPath(look)
    if not scope then return false end
    local t = DUI:Get(scope, path)
    return type(t) == "table" and t.global == false
end

-- A panel's or window's background opacity, from its section's look (nil:
-- General's window opacity).
function Style.BackAlpha(look)
    local t = Style.LookOf(look)
    return t and type(t.windowAlpha) == "number" and t.windowAlpha or Style.BACKGROUND_ALPHA
end

-- A window's background opacity. scope is the module whose look it wears
-- (Style.Shell's opts.window, Win.New's spec.back). true (a small window with
-- no setting of its own) uses the shared value.
function Style.WindowBack(scope)
    return Style.BackAlpha(type(scope) == "string" and scope or nil)
end

-- How much of the class color a "class" window background takes. Kept low so
-- the text on top stays easy to read.
Style.CLASS_BACK_MIX = 0.2
local backColor = { 0, 0, 0 }

-- The color behind a window or panel, from its section's look (nil: General's
-- windowTint: the look's own, a dark class tint or a picked color).
-- Read at paint time; one table is reused, so copy it before keeping it.
function Style.BackColor(look)
    local g = Style.LookOf(look)
    local base, mode = Style.BACKGROUND, g and g.windowTint
    if mode == "custom" then
        local c = g.windowTintColor
        if type(c) == "table" and type(c[1]) == "number" then
            backColor[1], backColor[2], backColor[3] = c[1], c[2], c[3]
            return backColor
        end
    elseif mode == "class" then
        local _, token = UnitClass("player")
        local r, gr, b = Style.RawClassColor(token)
        if r then
            local k = Style.CLASS_BACK_MIX
            backColor[1] = base[1] + (r * 0.5 - base[1]) * k
            backColor[2] = base[2] + (gr * 0.5 - base[2]) * k
            backColor[3] = base[3] + (b * 0.5 - base[3]) * k
            return backColor
        end
    end
    return base
end
Style.NEUTRAL = { 0.42, 0.42, 0.44 }
Style.ACCENT = { 0.72, 0.7, 0.66 } -- #b8b3a8, a soft warm gray that's easy on the eyes

-- Text colors by meaning, the one set all Daylight UI's text paints from: tooltips,
-- windows, panels and the options window alike. Brightest to dimmest: TITLE
-- and VALUE white, TEXT soft white, LABEL tan, OFF dim, all warm and never a
-- neutral gray. Color only where a glance needs it (Style.Pop) or when a thing
-- has a color of its own (quality, difficulty, class).
Style.INK = {
    TITLE = { 1, 1, 1 }, -- a tooltip's or card's title
    VALUE = { 1, 1, 1 }, -- a number, a name, a value
    TEXT  = { 0.949, 0.933, 0.902 }, -- #f2eee6 soft white: a sentence, a row, a button, what a click does
    LABEL = { 0.76, 0.71, 0.62 }, -- a label, an unselected tab, "nothing here"
    OFF   = { 0.55, 0.51, 0.45 }, -- truly unavailable: locked, not learned, empty
    GOOD  = { 0.55, 0.85, 0.55 }, -- done, complete
    WARN  = { 0.95, 0.72, 0.32 }, -- in progress, running low
    BAD   = { 0.93, 0.36, 0.30 }, -- not started, nearly out
    DAMAGE = { 0.93, 0.50, 0.44 }, -- a damage amount in a sentence, softer than BAD (which means "out")
    MONEY = { 1, 0.82, 0 },         -- gold
}

-- A color per stat, in tooltips and the character window: melee stats warm, caster
-- stats blue and violet, defense steel, healing and health green.
do
    local MELEE, CASTER, DEFENSE = { 0.94, 0.48, 0.42 }, { 0.80, 0.62, 1.00 }, { 0.70, 0.80, 0.92 }
    Style.STAT_COLORS = {
        Strength = MELEE, ["Attack Power"] = MELEE, ["Ranged Attack Power"] = MELEE,
        Agility = { 0.96, 0.80, 0.42 }, ["Attack Speed"] = { 0.96, 0.80, 0.42 },
        Stamina = { 0.96, 0.64, 0.38 },
        Intellect = { 0.46, 0.70, 1.00 },
        Spirit = { 0.52, 0.88, 0.84 },
        Hit = { 1.00, 0.86, 0.56 }, Crit = { 1.00, 0.62, 0.48 },
        ["Spell Power"] = CASTER, ["Spell Damage"] = CASTER,
        ["Spell Hit"] = { 0.62, 0.76, 1.00 }, ["Spell Crit"] = { 0.90, 0.64, 1.00 },
        ["Spell Penetration"] = { 0.72, 0.56, 0.96 },
        Healing = Style.INK.GOOD, ["Health per 5 sec"] = Style.INK.GOOD,
        Defense = DEFENSE, Dodge = DEFENSE, Parry = DEFENSE, Block = DEFENSE, ["Block Value"] = DEFENSE,
        Armor = { 0.82, 0.77, 0.68 },
        ["All Resistances"] = { 0.92, 0.86, 0.74 },
    }
    if DUI.IS_RETAIL then
        local S = Style.STAT_COLORS
        S["Critical Strike"], S.Haste, S.Mastery, S.Versatility = S.Crit, S["Attack Speed"], CASTER, DEFENSE
        S.Leech, S.Avoidance, S.Speed = Style.INK.GOOD, DEFENSE, S["Attack Speed"]
    end
end

-- Retail's specs, by spec id: a color for the spec's name wherever it is written.
-- Picked from what the spec is about, bright enough to read on a dark window, and
-- far enough apart within a class to tell its specs at a glance.
Style.SPEC_COLORS = {
    [71] = { 0.87, 0.62, 0.38 }, [72] = { 0.95, 0.38, 0.32 }, [73] = { 0.56, 0.72, 0.88 },       -- Arms, Fury, Protection
    [65] = { 1.00, 0.88, 0.50 }, [66] = { 0.55, 0.74, 0.95 }, [70] = { 0.95, 0.50, 0.42 },       -- Holy, Protection, Retribution
    [253] = { 0.93, 0.62, 0.32 }, [254] = { 0.50, 0.78, 0.95 }, [255] = { 0.58, 0.82, 0.40 },    -- Beast Mastery, Marksmanship, Survival
    [259] = { 0.56, 0.84, 0.38 }, [260] = { 0.96, 0.72, 0.32 }, [261] = { 0.70, 0.56, 0.94 },    -- Assassination, Outlaw, Subtlety
    [256] = { 0.95, 0.74, 0.46 }, [257] = { 1.00, 0.94, 0.68 }, [258] = { 0.68, 0.50, 0.94 },    -- Discipline, Holy, Shadow
    [250] = { 0.94, 0.36, 0.36 }, [251] = { 0.45, 0.77, 1.00 }, [252] = { 0.55, 0.84, 0.36 },    -- Blood, Frost, Unholy
    [262] = { 0.98, 0.58, 0.32 }, [263] = { 0.48, 0.68, 1.00 }, [264] = { 0.36, 0.84, 0.70 },    -- Elemental, Enhancement, Restoration
    [62] = { 0.80, 0.54, 0.98 }, [63] = { 1.00, 0.52, 0.28 }, [64] = { 0.50, 0.82, 1.00 },       -- Arcane, Fire, Frost
    [265] = { 0.56, 0.80, 0.42 }, [266] = { 0.72, 0.52, 0.94 }, [267] = { 1.00, 0.50, 0.30 },    -- Affliction, Demonology, Destruction
    [268] = { 0.94, 0.70, 0.36 }, [270] = { 0.38, 0.86, 0.66 }, [269] = { 0.52, 0.78, 0.98 },    -- Brewmaster, Mistweaver, Windwalker
    [102] = { 0.62, 0.62, 1.00 }, [103] = { 0.98, 0.66, 0.30 }, [104] = { 0.80, 0.58, 0.42 }, [105] = { 0.48, 0.84, 0.46 }, -- Balance, Feral, Guardian, Restoration
    [577] = { 0.62, 0.88, 0.34 }, [581] = { 0.96, 0.48, 0.34 }, [1480] = { 0.66, 0.52, 0.98 },   -- Havoc, Vengeance, Devourer
    [1467] = { 0.97, 0.46, 0.36 }, [1468] = { 0.42, 0.86, 0.60 }, [1473] = { 0.90, 0.72, 0.42 }, -- Devastation, Preservation, Augmentation
}

-- A spec's color, or nil when there is none: Forever, no spec yet, a hidden id.
function Style.SpecColor(id)
    if not DUI.IS_RETAIL or type(id) ~= "number" or DUI.IsSecret(id) then return nil end
    return Style.SPEC_COLORS[id]
end

-- The pop color: the player's accent, read at paint time (Style.Accent is below).
function Style.Pop() return Style.Accent() end

-- Paints a font string in a Style.INK role, or "pop" for the accent.
function Style.InkText(fs, role, a)
    if role == "pop" then
        local r, g, b = Style.Accent()
        fs:SetTextColor(r, g, b, a or 1)
    else
        -- Through the palette, so a theme's colors reach text painted before it.
        DUI.Palette.Paint(fs, "SetTextColor", Style.INK[role] or Style.INK.TEXT, a or 1)
    end
end
Style.REACTION = {
    hostile = { 0.85, 0.22, 0.20 },
    hostilePlayer = { 1, 0, 0 }, -- Blizzard's hostile player name, without softening
    neutral = { 0.95, 0.78, 0.25 },
    friendly = { 0.30, 0.78, 0.32 },
}
Style.CAST = { normal = { 0.78, 0.62, 0.30 }, locked = { 0.42, 0.42, 0.45 } }
-- Power colors that replace Blizzard's where its base is too harsh to soften well.
Style.POWER = { MANA = { 0.22, 0.42, 0.86 } }
Style.POWER_FALLBACK = { 0.22, 0.42, 0.86 }

local function general() return DUI.DB.General() end

-- The look a shell is drawn with: its section's (opts.look, or the window
-- scope in opts.window) while that section's global style is off, else General's.
local function shellLook(s)
    local o = s and s.opts
    if not o then return general() end
    local look = o.look or (type(o.window) == "string" and o.window) or nil
    if not look then return general() end
    return Style.LookOf(look) or general()
end
Style.ShellLook = shellLook
local isSecret = DUI.IsSecret

-- Colors

-- Dark and soft: pull the color toward its own gray (softness), then dim it
-- (brightness), so class colors look muted rather than pastel.
function Style.Soften(r, g, b, amount, brightness)
    local gen = general()
    local base = DUI.DB.GENERAL_DEFAULTS
    amount = amount or gen.softness or base.softness
    brightness = brightness or gen.brightness or base.brightness
    local gray = r * 0.299 + g * 0.587 + b * 0.114
    r, g, b = r + (gray - r) * amount, g + (gray - g) * amount, b + (gray - b) * amount
    return r * brightness, g * brightness, b * brightness
end

function Style.Lighten(r, g, b, amount)
    return r + (1 - r) * amount, g + (1 - g) * amount, b + (1 - b) * amount
end

-- Aura times. The client writes an aura button's time itself (the time can be
-- secret), and by default it writes "13 m". This formatter makes it "13m",
-- "7s", "2h": whole units, the largest that fits, but minutes up to two hours, so
-- a 90 minute buff never reads "1h".

-- Rounded up to the second like a countdown, the way the bars' clock is, so an
-- aura's icon and its bar always read the same number. Each step starts just
-- past the last value the one before can show (59.5 reads "1m", never "60s").
-- Nothing at 0: an aura with no end reports 0 left, and "0s" would read as expiring.
Style.DURATION_STEPS = {
    { threshold = 0, format = "" },
    { threshold = 0.001, format = "%ds" },
    { threshold = 59.0001, format = "%dm", div = 60 },
    { threshold = 7199.0001, format = "%dh", div = 3600 },
    { threshold = 86399.0001, format = "%dd", div = 86400 },
}

local durationFormatters = {}

-- upTo: seconds from which nothing is shown (a time shown only once it runs
-- low). nil shows every time.
function Style.DurationFormatter(upTo)
    local key = upTo or "all"
    if durationFormatters[key] ~= nil then return durationFormatters[key] or nil end
    durationFormatters[key] = false
    local make = C_StringUtil and C_StringUtil.CreateNumericRuleFormatter
    if type(make) ~= "function" then return nil end
    local rounding = Enum and Enum.NumericRuleFormatRounding
    local steps = {}
    -- Rounded up, a time just under upTo already reads as upTo (59.5 s is 1m),
    -- so the cut comes a second early.
    local cut = upTo and (upTo > 1 and upTo - 0.9999 or upTo)
    for _, s in ipairs(Style.DURATION_STEPS) do
        if cut and s.threshold >= cut then break end
        local step = { threshold = s.threshold, format = s.format, step = 1 }
        if rounding and rounding.Up then step.rounding = rounding.Up end
        if s.div then step.components = { { div = s.div, step = 1 } } end
        steps[#steps + 1] = step
    end
    if cut then steps[#steps + 1] = { threshold = cut, format = "", step = 1 } end
    local ok, f = DUI.SafeReturn(make)
    if ok and f and DUI.SafeCall(f.SetBreakpoints, f, steps) then durationFormatters[key] = f end
    return durationFormatters[key] or nil
end

-- A clock for bar times: "5", "42", "2:58", "90m" over an hour, then "2h". Rounded up
-- to the second like a countdown. The rounding is applied to the whole value
-- first (the parts only divide), so 59.6 reads "1:00", never "0:60" or "60"
-- (the format EllesmereUI ships on this client): each step starts just past
-- the last value the previous one can show. Nothing at 0, since an aura with
-- no end reports 0 left.
Style.CLOCK_STEPS = {
    { threshold = 0, format = "" },
    { threshold = 0.001, format = "%d", round = true },
    { threshold = 59.0001, format = "%d:%02d", parts = { { div = 60 }, { mod = 60 } } },
    { threshold = 3599.0001, format = "%dm", parts = { { div = 60 } } },
    { threshold = 7199.0001, format = "%dh", parts = { { div = 3600 } } },
}

local clockFormatter

function Style.ClockFormatter()
    if clockFormatter ~= nil then return clockFormatter or nil end
    clockFormatter = false
    local make = C_StringUtil and C_StringUtil.CreateNumericRuleFormatter
    if type(make) ~= "function" then return nil end
    local rounding = Enum and Enum.NumericRuleFormatRounding
    local steps = {}
    for i, s in ipairs(Style.CLOCK_STEPS) do
        local step = { threshold = s.threshold, format = s.format }
        if s.parts or s.round then
            step.step = 1
            if rounding and rounding.Up then step.rounding = rounding.Up end
            step.components = s.parts
        end
        steps[i] = step
    end
    local ok, f = DUI.SafeReturn(make)
    if ok and f and DUI.SafeCall(f.SetBreakpoints, f, steps) then clockFormatter = f end
    return clockFormatter or nil
end

-- Hands an aura button its time text, in Daylight UI's format when the client has the
-- formatter (the client's own otherwise).
-- textColor (optional): the client's color curve on the time left
-- (DurationTextBindingColorOptions). If refused, the time shows plain.
-- formatter (optional): another of Daylight UI's (Style.ClockFormatter for bars).
function Style.SetAuraTime(btn, fs, textColor, formatter)
    local f = formatter or Style.DurationFormatter()
    if textColor and pcall(btn.SetDurationText, btn, fs, { textFormatter = f, textColor = textColor }) then return true end
    if f and pcall(btn.SetDurationText, btn, fs, { textFormatter = f }) then return end
    btn:SetDurationText(fs)
end

-- The frame an icon's time and count belong on when the icon has a cooldown: a
-- child frame draws over its parent's own texts, so the sweep would shade them.
-- Not on the cooldown itself, which hides with its sweep.
function Style.OverSweep(btn, cd)
    local top = CreateFrame("Frame", nil, btn)
    top:SetAllPoints(btn)
    top:SetFrameLevel(cd:GetFrameLevel() + 2)
    return top
end

-- A soft light behind an aura button, shown by the client only on a buff you
-- can purge or steal, in its dispel type's color. Nothing is read, so it stays
-- correct in combat. colors maps dispel type -> { r, g, b }. harmful puts it
-- on debuffs with a dispel type instead (the button's group decides which
-- debuffs, e.g. the target's ones you can dispel). every puts it on any buff,
-- for a row whose filter already picked only those (nameplates). Returns the
-- texture, or nil when the client refuses. halo: one made by an earlier call,
-- handed to the client again after the button's ClearDispelTypeTextures.
Style.AURA_HALO = DUI.MEDIA .. "glow.png"
Style.AURA_HALO_REACH = 0.5 -- how far it spreads past the icon, as a share of its width
function Style.AuraHalo(btn, colors, harmful, every, halo)
    local styles = Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
    local steal = Enum and Enum.CustomAuraButtonDispelTypeStealableFilter
    if not (btn.AddDispelTypeTexture and styles and styles.CustomAsset and steal) then return nil end
    halo = halo or btn:CreateTexture(nil, "BACKGROUND", nil, -8)
    halo:SetTexture(Style.AURA_HALO)
    halo:SetBlendMode("ADD")
    halo:Show()
    -- A buff without a type (rare on a purgeable one) takes Magic's light.
    local assets, tints = dispelSet(colors, Style.AURA_HALO, nil, "Magic")
    local ok = pcall(btn.AddDispelTypeTexture, btn, halo, {
        showWhenHarmful = harmful and true or false, showWhenHelpful = not harmful,
        showWithoutDispelType = not harmful, stealableFilter = not (harmful or every) and steal.Stealable or nil,
        style = styles.CustomAsset,
        customDispelAssetMap = assets, customDispelColorMap = tints,
    })
    if not ok then halo:Hide() return nil end
    return halo
end

-- Fits a halo to its button's width w (where the button is sized).
function Style.PlaceAuraHalo(halo, btn, w)
    if not halo then return end
    local d = w * Style.AURA_HALO_REACH
    halo:ClearAllPoints()
    halo:SetPoint("TOPLEFT", btn, "TOPLEFT", -d, d)
    halo:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", d, -d)
end

function Style.Neutral()
    local n = Style.NEUTRAL
    return n[1], n[2], n[3]
end

-- The accent: Daylight's warm gray (Style.ACCENT), the Daylight gradient's
-- middle purple, the player's class color, the class gradient pair, or a
-- custom color (the Appearance setting). Everything that highlights asks for
-- it here, so a change repaints them all.
Style.ACCENTS = { daylight = "Daylight", gradient = "Daylight gradient", class = "Class color",
    classGradient = "Class gradient", custom = "Custom color", customGradient = "Custom gradient" }
Style.ACCENT_ORDER = { "daylight", "gradient", "class", "classGradient", "custom", "customGradient" }
-- The Daylight gradient (the logo's, blue to orange). Filled shapes sweep
-- across it, while text and thin lines take its middle purple, or in a list
-- each row takes its own spot along the sweep (Style.AccentAt).
Style.GRADIENT = { { 0.118, 0.565, 1 }, { 1, 0.604, 0.122 } }
Style.GRADIENT_MID = { 0.635, 0.369, 0.780 }      -- #a25ec7
-- The whole sweep (blue, purple, pink, orange) as an image, for a bar or a
-- line. A plain two-color blend from blue to orange passes through gray, so a
-- shape's own blend stops at the pink instead.
Style.GRADIENT_FILE = DUI.MEDIA .. "gradient-daylight.png"
Style.GRADIENT_SHAPE = { { 0.118, 0.565, 1 }, { 0.902, 0.353, 0.447 } }   -- #1e90ff to #e65a72
-- The same two and their middle on the options window, the setup guide and the other
-- pages about Daylight UI itself, which don't follow the accent (the Classic theme
-- turns them bronze).
Style.BRAND_SHAPE, Style.BRAND_MID = Style.GRADIENT_SHAPE, Style.GRADIENT_MID

-- The class gradient accent: the player's class pair (General > Gradients,
-- palette and edits included, unsoftened like the class color accent), with
-- its dark end lifted CLASS_LIFT toward the light one so a line or word at
-- that end still reads on Daylight UI's dark frames. The same tables are kept until
-- the pair's numbers change, so a painter caching on them stays valid.
Style.CLASS_LIFT = 0.35
local classPair = { raw = {} }

local function classAccent()
    local G = DUI.Gradients
    local _, token = UnitClass("player")
    if not G or type(token) ~= "string" or not G.Has(token) then return nil end
    local lo, hi = G.RGB(token)
    local c, raw = classPair, classPair.raw
    if c.token ~= token or raw[1] ~= lo[1] or raw[2] ~= lo[2] or raw[3] ~= lo[3]
        or raw[4] ~= hi[1] or raw[5] ~= hi[2] or raw[6] ~= hi[3] then
        local k = Style.CLASS_LIFT
        c.token, c.raw = token, { lo[1], lo[2], lo[3], hi[1], hi[2], hi[3] }
        c.lo = { lo[1] + (hi[1] - lo[1]) * k, lo[2] + (hi[2] - lo[2]) * k, lo[3] + (hi[3] - lo[3]) * k }
        c.hi = { hi[1], hi[2], hi[3] }
        c.mid = { (c.lo[1] + hi[1]) / 2, (c.lo[2] + hi[2]) / 2, (c.lo[3] + hi[3]) / 2 }
    end
    return c
end
-- The player's class pair (its dark end lifted, as the class accent draws
-- it): { lo, hi, mid }, nil when the class isn't known. Shared, never write into it.
Style.ClassPair = classAccent

-- The custom gradient accent: two to five colors the player picks
-- (General `accentGradient`, its `count` and colors c1 to c5). Kept in the
-- same tables until a number changes, like the class pair.
Style.CUSTOM_STOPS_MAX = 5
-- A fresh copy of the custom gradient accent's default colors, which a bar's
-- own custom gradient starts on too (for a module's defaults).
function Style.DefaultStops()
    local d = DUI.DB.GENERAL_DEFAULTS.accentGradient
    local out = { count = d.count }
    for i = 1, Style.CUSTOM_STOPS_MAX do
        local c = d["c" .. i]
        out["c" .. i] = { c[1], c[2], c[3] }
    end
    return out
end

-- A saved custom gradient ({ count, c1 to c5 }) read into { stops, lo, hi,
-- mid }, or nil when it's missing or broken. The answer is kept per settings
-- table until a number in it changes, so the same tables come back and a
-- painter can tell nothing changed.
local stopsOf = setmetatable({}, { __mode = "k" })

function Style.StopsOf(s)
    if type(s) ~= "table" then return nil end
    local n = math.max(2, math.min(Style.CUSTOM_STOPS_MAX, math.floor(tonumber(s.count) or 2)))
    local p = stopsOf[s]
    local same = p ~= nil and #p.stops == n
    for i = 1, n do
        local c = s["c" .. i]
        if type(c) ~= "table" or type(c[1]) ~= "number" or type(c[2]) ~= "number" or type(c[3]) ~= "number" then
            return nil
        end
        local k = same and p.stops[i]
        same = k and k[1] == c[1] and k[2] == c[2] and k[3] == c[3]
    end
    -- Read on every paint of a bar, so an unchanged one makes no garbage.
    if same then return p end
    p = { stops = {} }
    for i = 1, n do
        local c = s["c" .. i]
        p.stops[i] = { c[1], c[2], c[3] }
    end
    p.lo, p.hi = p.stops[1], p.stops[n]
    p.mid = { Style.StopsAt(p.stops, 0.5) }
    stopsOf[s] = p
    return p
end

-- Accents other addons add (API.md "Accents"), as "<plugin>:<key>" in the
-- Accent color menu: { saved = the stops as the custom gradient saves them,
-- one = the color when it's a single one }.
Style.PLUGIN_ACCENTS = {}

-- Adds or updates one. spec: label, stops ({ r, g, b } each, 1 to 5), owner.
function Style.AddAccent(key, spec)
    local saved = { count = #spec.stops }
    for i, c in ipairs(spec.stops) do saved["c" .. i] = { c[1], c[2], c[3] } end
    if not Style.PLUGIN_ACCENTS[key] then Style.ACCENT_ORDER[#Style.ACCENT_ORDER + 1] = key end
    Style.ACCENTS[key] = spec.owner and string.format("%s (%s)", spec.label, spec.owner) or spec.label
    Style.PLUGIN_ACCENTS[key] = { saved = saved, one = #spec.stops == 1 and saved.c1 or nil }
    if general().accent == key and DUI.NotifyStyleChanged then DUI.NotifyStyleChanged() end
end

-- The accent in effect: one whose addon is gone reads as the default (the
-- saved pick is kept for when it's back).
local function accentKey()
    local a = general().accent
    if type(a) == "string" and string.find(a, ":", 1, true) and not Style.PLUGIN_ACCENTS[a] then
        return DUI.DB.GENERAL_DEFAULTS.accent
    end
    return a
end

-- Color softness (General accentSoftness): the accent eased toward its own
-- gray, as bars are softened but without their dimming. 0 leaves it as picked.
-- Color softness's helpers, in one table: this file is near the limit of locals.
local soft = {}
function soft.k()
    local k = general().accentSoftness
    if type(k) ~= "number" or k <= 0 then return 0 end
    return math.min(1, k)
end

function soft.ease(r, g, b, k)
    k = k or soft.k()
    if k == 0 then return r, g, b end
    local gray = r * 0.299 + g * 0.587 + b * 0.114
    return r + (gray - r) * k, g + (gray - g) * k, b + (gray - b) * k
end

-- A gradient ({ lo, hi, mid, stops? }) with Color softness applied. The same
-- tables come back until the gradient or the softness changes, so painters
-- caching on them stay valid.
soft.of = setmetatable({}, { __mode = "k" })
function soft.eased(p)
    local k = soft.k()
    if not p or k == 0 then return p end
    local e = soft.of[p]
    if e and e.k == k and e.lo == p.lo and e.hi == p.hi and e.stops == p.stops then return e.out end
    local function one(c) return { soft.ease(c[1], c[2], c[3], k) } end
    local out = { lo = one(p.lo), hi = one(p.hi), mid = one(p.mid) }
    if p.stops then
        out.stops = {}
        for i, c in ipairs(p.stops) do out.stops[i] = one(c) end
    end
    soft.of[p] = { k = k, lo = p.lo, hi = p.hi, stops = p.stops, out = out }
    return out
end

-- The gradient the "custom" sweep draws: a plugin's accent when one is picked,
-- else the player's own custom gradient. Raw, before Color softness.
function soft.rawCustom()
    local p = Style.PLUGIN_ACCENTS[accentKey()]
    if p then return (not p.one) and Style.StopsOf(p.saved) or nil end
    return Style.StopsOf(general().accentGradient)
end

-- Daylight's sweep as a custom gradient: softened, it can't draw from its
-- image, so bars and lists run its eased colors instead and shapes its eased ends.
local function customAccent()
    if accentKey() == "gradient" then
        soft.daylight = soft.daylight or { stops = Style.SWEEP, lo = Style.GRADIENT_SHAPE[1],
            hi = Style.GRADIENT_SHAPE[2], mid = Style.GRADIENT_MID }
        return soft.eased(soft.daylight)
    end
    return soft.eased(soft.rawCustom())
end

-- The class gradient accent as drawn, with Color softness applied.
function soft.class()
    return soft.eased(classAccent())
end

-- The spot t (0 to 1) along a list of { r, g, b } stops, evenly spaced.
function Style.StopsAt(stops, t)
    t = math.max(0, math.min(1, t)) * (#stops - 1)
    local i = math.min(#stops - 1, math.floor(t) + 1)
    local f, a, b = t - (i - 1), stops[i], stops[i + 1]
    return a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f
end

-- Every color of a custom gradient accent with more than two, left to right
-- (shared tables, don't modify), or nil.
function Style.AccentStops()
    if Style.AccentSweep() ~= "custom" then return nil end
    local stops = customAccent().stops
    return #stops > 2 and stops or nil
end

-- The custom gradient's colors regardless of the current accent (the setup
-- guide's swatch), or nil.
function Style.CustomAccentStops()
    local p = Style.StopsOf(general().accentGradient)
    return p and p.stops
end

-- The class gradient accent's two ends regardless of the current accent (the
-- setup guide's swatch). Nil while the class isn't known.
function Style.ClassAccentPair()
    local c = classAccent()
    if c then return c.lo, c.hi end
end

-- Which gradient the accent is: "daylight" (the logo's sweep), "class" (the
-- class pair), "custom" (the player's own colors) or nil (a single color).
-- The class one falls back to a single color while the class isn't known.
-- Anything but "daylight" is drawn from AccentPair across a shape.
function Style.AccentSweep()
    if DUI.Gradients and DUI.Gradients.Flat() then return nil end -- General > Gradients off means one color
    local a = accentKey()
    if a == "gradient" then return soft.k() > 0 and "custom" or "daylight" end
    if a == "classGradient" and classAccent() then return "class" end
    if (a == "customGradient" or Style.PLUGIN_ACCENTS[a]) and customAccent() then return "custom" end
    return nil
end

function Style.GradientAccent() return Style.AccentSweep() ~= nil end

-- A gradient accent's two ends for a shape or line, left to right, as
-- { r, g, b } (shared tables, don't modify), or nil for a single-color accent.
-- The Daylight one stops at the pink (Style.GRADIENT_SHAPE).
function Style.AccentPair()
    local kind = Style.AccentSweep()
    if kind == "daylight" then return Style.GRADIENT_SHAPE[1], Style.GRADIENT_SHAPE[2] end
    if kind == "class" then
        local c = soft.class()
        return c.lo, c.hi
    end
    if kind == "custom" then
        local c = customAccent()
        return c.lo, c.hi
    end
    return nil
end

-- The whole sweep's stops (blue, purple, pink, orange), as DUI.GradientText uses.
Style.SWEEP = { { 0.118, 0.565, 1 }, { 0.635, 0.369, 0.780 }, { 0.902, 0.353, 0.447 }, { 1, 0.604, 0.122 } }

-- The accent at position t down a list (0 to 1). With a gradient accent it's
-- that spot along it, so a list runs blue to orange (or dark to light in the
-- class pair); otherwise just the accent.
function Style.AccentAt(t)
    local kind = type(t) == "number" and Style.AccentSweep()
    if kind == "daylight" then return Style.SweepAt(t) end
    if kind == "class" then
        local c = soft.class()
        local lo, hi = c.lo, c.hi
        t = math.max(0, math.min(1, t))
        return lo[1] + (hi[1] - lo[1]) * t, lo[2] + (hi[2] - lo[2]) * t, lo[3] + (hi[3] - lo[3]) * t
    end
    if kind == "custom" then return Style.StopsAt(customAccent().stops, t) end
    return Style.Accent()
end

-- Text in the accent. With a gradient accent it's colored letter by letter
-- along it (draw on a white font color); otherwise unchanged. Returns the
-- text and whether it was colored. Anything that isn't a plain string (a
-- secret name) is returned unchanged. Each text's colored copy is kept, since
-- the same names and labels are painted again and again.
Style.ACCENT_TEXT_KEEP = 256
local accentTexts, accentTextCount = {}, 0
local accentChars, accentOut = {}, {}
function Style.AccentText(text)
    local kind = Style.AccentSweep()
    if not kind or type(text) ~= "string" or isSecret(text) or text == "" then
        return text, false
    end
    if kind == "daylight" then return DUI.GradientText(text), true end
    -- The class pair and the custom stops are new tables whenever a color in
    -- them changes, so a kept text painted from the same table is never stale.
    local from = kind == "class" and soft.class().lo or customAccent().stops
    local kept = accentTexts[text]
    if kept and kept.kind == kind and kept.from == from then return kept.out, true end
    local chars, out = accentChars, accentOut
    local n = 0
    for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + 1; chars[n] = ch end
    for i = 1, n do
        local r, g, b = Style.AccentAt(n > 1 and (i - 1) / (n - 1) or 0.5)
        out[i] = string.format("|cff%02x%02x%02x%s", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5),
            math.floor(b * 255 + 0.5), chars[i])
    end
    out[n + 1] = "|r"
    local result = table.concat(out, "", 1, n + 1)
    for i = 1, n + 1 do chars[i], out[i] = nil, nil end
    if not kept then
        -- Capped, since names and counts come and go.
        if accentTextCount >= Style.ACCENT_TEXT_KEEP then accentTexts, accentTextCount = {}, 0 end
        kept = {}
        accentTexts[text] = kept
        accentTextCount = accentTextCount + 1
    end
    kept.kind, kept.from, kept.out = kind, from, result
    return result, true
end

-- Paints a font string in the accent: letter by letter with a gradient
-- accent, otherwise the single color.
function Style.PaintAccentText(fs, text)
    local coloured, on = Style.AccentText(text)
    fs:SetText(coloured)
    if on then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(Style.Accent()) end
end

-- A showpiece's sweep (the level-up light): the class pair when the class
-- gradient is the accent, else the Daylight sweep regardless of accent.
function Style.SplashAt(t)
    local kind = Style.AccentSweep()
    if kind == "class" or kind == "custom" then return Style.AccentAt(t) end
    return Style.SweepAt(t)
end

-- The spot t (0 to 1) along the Daylight sweep regardless of accent. No t
-- means the middle purple (a list of one).
function Style.SweepAt(t)
    if type(t) ~= "number" then
        local m = Style.GRADIENT_MID
        return m[1], m[2], m[3]
    end
    return Style.StopsAt(Style.SWEEP, t)
end

function soft.raw()
    local g = general()
    local a = accentKey()
    if a == "custom" then
        local c = g.accentColor
        if type(c) == "table" and type(c[1]) == "number" then return c[1], c[2], c[3] end
    end
    if a == "gradient" then
        local m = Style.GRADIENT_MID
        return m[1], m[2], m[3]
    end
    if a == "classGradient" then
        local c = classAccent()
        if c then return c.mid[1], c.mid[2], c.mid[3] end
    end
    local plugin = Style.PLUGIN_ACCENTS[a]
    if plugin and plugin.one then return plugin.one[1], plugin.one[2], plugin.one[3] end
    if a == "customGradient" or plugin then
        local c = soft.rawCustom()
        if c then return c.mid[1], c.mid[2], c.mid[3] end
    end
    if a == "class" or a == "classGradient" then
        local _, token = UnitClass("player")
        local r, gr, b = Style.RawClassColor(token)
        if r then return r, gr, b end
    end
    local a = Style.ACCENT
    return a[1], a[2], a[3]
end

-- The accent as one color (a gradient's middle), with Color softness applied.
function Style.Accent()
    local r, g, b = soft.raw()
    return soft.ease(r, g, b)
end

-- A filled shape in the accent: the gradient across it when the accent is a
-- gradient, otherwise the single color. (A plain vertex color set afterward
-- clears a gradient, so switching back needs nothing more.) orientation is
-- optional; "VERTICAL" runs bottom (dark) to top (light).
function Style.PaintAccent(tex, alpha, orientation)
    alpha = alpha or 1
    local a, b = Style.AccentPair()
    if a and tex.SetGradient and CreateColor then
        tex:SetVertexColor(1, 1, 1, alpha)
        Style.Gradient(tex, orientation or "HORIZONTAL", a[1], a[2], a[3], alpha, b[1], b[2], b[3], alpha)
        return
    end
    local r, g, b = Style.Accent()
    tex:SetVertexColor(r, g, b, alpha)
end

-- A class's own color, unsoftened: a class color addon's (CUSTOM_CLASS_COLORS)
-- first, else the game's. Returns r, g, b, or nil for a secret, missing or unknown token.
function Style.RawClassColor(token)
    if type(token) ~= "string" or isSecret(token) then return nil end
    local c = type(CUSTOM_CLASS_COLORS) == "table" and CUSTOM_CLASS_COLORS[token]
    if type(c) ~= "table" or type(c.r) ~= "number" then
        c = type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[token]
    end
    if type(c) ~= "table" or type(c.r) ~= "number" then return nil end
    return c.r, c.g, c.b
end

function Style.ClassColor(token)
    local r, g, b = Style.RawClassColor(token)
    if not r then return Style.Neutral() end
    return Style.Soften(r, g, b)
end

-- The same for text. A class that can't be read (secret, missing, unknown) is
-- warm white (INK.VALUE) rather than the bars' neutral gray.
function Style.ClassTextColor(token)
    if isSecret(token) or token == nil then return Style.INK.VALUE[1], Style.INK.VALUE[2], Style.INK.VALUE[3] end
    if not Style.RawClassColor(token) then return Style.INK.VALUE[1], Style.INK.VALUE[2], Style.INK.VALUE[3] end
    return Style.ClassColor(token)
end

-- A class's icon for any window: the set the player picked in the unit frame
-- settings (DUI.ClassIcon), or Daylight UI's own art when that module is off.
-- who = their spec's id, a unit or a guid: their spec's icon when Portrait Icons
-- shows specs. Returns file, left, right, top, bottom, or nil for an unknown class.
Style.CLASS_ICON_TOKENS = {
    WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true,
    SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true,
    DEATHKNIGHT = true, MONK = true, DEMONHUNTER = true, EVOKER = true,
}
function Style.ClassIcon(token, who)
    if type(token) ~= "string" or isSecret(token) then return nil end
    if type(DUI.ClassIcon) == "function" then
        local file, l, r, t, b, square = DUI.ClassIcon(token, who)
        if file then return file, l, r, t, b, square end
    end
    if Style.CLASS_ICON_TOKENS[token] then
        return DUI.MEDIA .. "class\\" .. string.lower(token) .. ".tga", 0, 1, 0, 1
    end
end

function Style.ReactionColor(reaction)
    if isSecret(reaction) or reaction == nil then return Style.Neutral() end
    local c
    if reaction <= 3 then
        c = Style.REACTION.hostile
    elseif reaction == 4 then
        c = Style.REACTION.neutral
    else
        c = Style.REACTION.friendly
    end
    return Style.Soften(c[1], c[2], c[3])
end

function Style.PowerColor(token)
    local known = not isSecret(token) and token ~= nil
    local own = known and Style.POWER[token]
    if own then return Style.Soften(own[1], own[2], own[3]) end
    local c = known and PowerBarColor and PowerBarColor[token]
    if c then return Style.Soften(c.r, c.g, c.b) end
    local f = Style.POWER_FALLBACK
    return Style.Soften(f[1], f[2], f[3])
end

-- Shell: shadow outside, rounded border, faint bevel, translucent background.
-- It only adds layers to the frame it's given, so it works on any frame.
-- Lookups use weak-keyed tables, never fields on the frame.

local shellOf = setmetatable({}, { __mode = "k" })
local shells = setmetatable({}, { __mode = "k" })

local CORNER_KEYS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
local ENDS = { "left", "right" }
local EDGE_KEYS = { "TOP", "BOTTOM", "LEFT", "RIGHT" }
-- The end a border piece lies at (top and bottom run end to end).
local END_OF = { LEFT = "left", TOPLEFT = "left", BOTTOMLEFT = "left",
    RIGHT = "right", TOPRIGHT = "right", BOTTOMRIGHT = "right" }
-- Every outline piece, the shadow sides a seam can hide (with their corners),
-- and each end's top and bottom corner points. Key lists are built once
-- because a layout runs for every plate in a crowd.
local BORDER_KEYS = { "TOP", "BOTTOM", "LEFT", "RIGHT", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
local SEAM_PIECES = { { "TOP", "TOPLEFT", "TOPRIGHT" }, { "BOTTOM", "BOTTOMLEFT", "BOTTOMRIGHT" } }
local TOP_AT = { left = "TOPLEFT", right = "TOPRIGHT", LEFT = "TOPLEFT", RIGHT = "TOPRIGHT" }
local BOTTOM_AT = { left = "BOTTOMLEFT", right = "BOTTOMRIGHT", LEFT = "BOTTOMLEFT", RIGHT = "BOTTOMRIGHT" }
local CORNER_COORDS = {
    TOPLEFT = { 0, 1, 0, 1 }, TOPRIGHT = { 1, 0, 0, 1 },
    BOTTOMLEFT = { 0, 1, 1, 0 }, BOTTOMRIGHT = { 1, 0, 1, 0 },
}
-- Corner caps sit just inside the border at each corner.
local FILLET_SIGN = {
    TOPLEFT = { 1, -1 }, TOPRIGHT = { -1, -1 }, BOTTOMLEFT = { 1, 1 }, BOTTOMRIGHT = { -1, 1 },
}
-- Masks that clear the inside of a rounded corner piece, leaving its ring. The
-- pieces are solid quarter discs that a frame's bars cover, but a frame with
-- only a background (a name tab, a tooltip) would show them.
local HOLE = {
    TOPLEFT = DUI.MEDIA .. "mask-hole-tl.png", TOPRIGHT = DUI.MEDIA .. "mask-hole-tr.png",
    BOTTOMLEFT = DUI.MEDIA .. "mask-hole-bl.png", BOTTOMRIGHT = DUI.MEDIA .. "mask-hole-br.png",
}
local OPPOSITE = { TOPLEFT = "BOTTOMRIGHT", TOPRIGHT = "BOTTOMLEFT", BOTTOMLEFT = "TOPRIGHT", BOTTOMRIGHT = "TOPLEFT" }
-- Shadow corners are centered on the border's inner corner point.
local SHADOW_ANCHOR = {
    TOPLEFT = { "BOTTOMRIGHT", 1, -1 }, TOPRIGHT = { "BOTTOMLEFT", -1, -1 },
    BOTTOMLEFT = { "TOPRIGHT", 1, 1 }, BOTTOMRIGHT = { "TOPLEFT", -1, 1 },
}

-- The shell's art and placements, for a frame that draws the same look its own
-- way (the nameplates' lean border, DaylightUI_Nameplates/Body.lua).
Style.SHELL_ART = {
    CORNER = CORNER, SHADOW = SHADOW, FILLET = FILLET, CORNER_COORDS = CORNER_COORDS,
    FILLET_SIGN = FILLET_SIGN, SHADOW_ANCHOR = SHADOW_ANCHOR, ShadowRound = shadowRound,
    -- The border glow's rings (ShellGlow.lua): corners, and a strip full at its
    -- bottom row that the edges turn to face outward. hollow: a round corner
    -- is cleared under the frame (Style.PlaceSoftRing).
    HALO = { square = haloRound, round = haloRound, edge = DUI.MEDIA .. "halo-edge.png", hollow = true },
}

local function cornerTexture(parent, layer, sublevel, file, key)
    local t = parent:CreateTexture(nil, layer, nil, sublevel)
    t:SetTexture(file, "CLAMP", "CLAMP")
    t:SetTexCoord(unpack(CORNER_COORDS[key]))
    return t
end

function Style.Shell(frame, opts)
    if frame.IsForbidden and frame:IsForbidden() then return nil end -- the game's, closed to addons
    if opts and opts.window then Style.MarkWindow(frame) end
    local s = shellOf[frame]
    if s then
        if opts then s.opts = opts end
        Style.LayoutShell(s)
        return s
    end
    s = CreateFrame("Frame", nil, frame)
    s:SetAllPoints(frame)
    s:SetFrameLevel(math.max(0, frame:GetFrameLevel() - 1))
    s:EnableMouse(false)
    s.opts = opts or {}
    -- opts.lean: a small icon's shell with a thin border that's never heavy,
    -- angled, filled or beveled (aura buttons, which the client builds ten per
    -- group whether they show or not). Only the outline, its caps and the shadow
    -- are created (with noBorder only the shadow) and it draws the same. Fixed at
    -- creation: such a shell can't take those looks later.
    s.lean = s.opts.lean == true
    local outline = not (s.lean and s.opts.noBorder)
    s.border, s.shadow = {}, {}
    for _, key in ipairs(CORNER_KEYS) do
        if outline then s.border[key] = cornerTexture(s, "BORDER", 0, CORNER, key) end
        s.shadow[key] = cornerTexture(s, "BACKGROUND", -8, SHADOW, key)
    end
    for _, key in ipairs(EDGE_KEYS) do
        if outline then
            local e = s:CreateTexture(nil, "BORDER", nil, 0)
            e:SetTexture(WHITE)
            s.border[key] = e
        end
        local se = s:CreateTexture(nil, "BACKGROUND", nil, -8)
        se:SetTexture(WHITE)
        s.shadow[key] = se
    end
    s.slantFill, s.band, s.bandSlant, s.lineSlant, s.fillet, s.bandCap = {}, {}, {}, {}, {}, {}
    if s.lean then
        -- Made now, its glow is made with it: a client's aura button takes no
        -- new textures later while auras are secret.
        s.making = true
        Style.FinishShell(frame, s, outline)
        s.making = nil
        return s
    end
    s.bg = s:CreateTexture(nil, "BACKGROUND", nil, -7)
    -- Solid border color behind an angled end, so the cut reads as border.
    for _, side in ipairs(ENDS) do
        local t = s:CreateTexture(nil, "BORDER", nil, 0)
        t:SetTexture(WHITE)
        t:Hide()
        s.slantFill[side] = t
    end
    -- The heavy border: a warm band inside the black outline, lit along its top,
    -- with a black line between it and the contents. At an angled end the band
    -- and that line are fills clipped to their own inset lines.
    for _, key in ipairs(CORNER_KEYS) do s.band[key] = cornerTexture(s, "BORDER", 1, CORNER, key) end
    for _, key in ipairs(EDGE_KEYS) do
        local e = s:CreateTexture(nil, "BORDER", nil, 1)
        e:SetTexture(WHITE)
        s.band[key] = e
    end
    for _, side in ipairs(ENDS) do
        s.bandSlant[side] = s:CreateTexture(nil, "BORDER", nil, 1)
        s.bandSlant[side]:SetTexture(WHITE)
        s.lineSlant[side] = s:CreateTexture(nil, "BORDER", nil, 2)
        s.lineSlant[side]:SetTexture(WHITE)
    end
    -- The lit line adds light to the band under it rather than covering it in
    -- one color: on a thin border the band's top is that same pixel, and a flat
    -- color there hid an accent or gradient band along the whole top edge.
    s.lit = s:CreateTexture(nil, "BORDER", nil, 2)
    s.lit:SetTexture(WHITE)
    s.lit:SetBlendMode("ADD")
    s.bevelTop = s:CreateTexture(nil, "BORDER", nil, 1)
    s.bevelBottom = s:CreateTexture(nil, "BORDER", nil, 1)
    return Style.FinishShell(frame, s, true)
end

-- The rest of a new shell, lean or not: its corner caps, then its first layout.
function Style.FinishShell(frame, s, outline)
    -- Corner caps sit above the frame's contents, so when the corner is rounder
    -- than the border is thick, the bars' corners follow the curve. They're a
    -- child of the shell so they fade and hide with it (an empty action slot's
    -- shell at alpha 0 left them as dots at its corners).
    if outline then
        s.over = CreateFrame("Frame", nil, s)
        s.over:SetAllPoints(frame)
        s.over:SetFrameLevel(frame:GetFrameLevel() + 10)
        s.over:EnableMouse(false)
        for _, key in ipairs(CORNER_KEYS) do s.fillet[key] = cornerTexture(s.over, "OVERLAY", 6, FILLET, key) end
    end
    shellOf[frame] = s
    shells[s] = true
    -- Laid out again when next shown if the style changed while hidden
    -- (Style.RepaintAll skips hidden shells). A shell on a frame the client
    -- restricts (an aura button in its container) can't take a script, so it's
    -- laid out immediately on every change instead. So is a quiet one: its
    -- OnShow would run inside the game's own Show of the frame, before the
    -- frame's OnShow, and taint what the game does there.
    local deferrable = not s.opts.quiet and pcall(s.SetScript, s, "OnShow", function(self)
        if self.dirty then Style.LayoutShell(self) end
    end)
    s.alwaysLayout = not deferrable
    Style.LayoutShell(s)
    return s
end

-- Puts a shell's pieces back on their plain art (the Classic theme's came off a
-- border that got too thin for it).
function Style.PlainShell(s)
    for _, list in ipairs({ s.border, s.band }) do
        for key, tex in pairs(list) do
            if CORNER_COORDS[key] then
                tex:SetTexture(CORNER, "CLAMP", "CLAMP")
                tex:SetTexCoord(unpack(CORNER_COORDS[key]))
            else
                tex:SetTexture(WHITE)
                tex:SetTexCoord(0, 1, 0, 1)
                for _, t in ipairs(Style.EdgePieces(tex) or {}) do
                    t:SetTexture(WHITE)
                    t:SetTexCoord(0, 1, 0, 1)
                end
            end
        end
    end
    for _, list in ipairs({ s.fillet, s.bandCap }) do
        for key, tex in pairs(list) do
            tex:SetTexture(FILLET, "CLAMP", "CLAMP")
            tex:SetTexCoord(unpack(CORNER_COORDS[key]))
        end
    end
    for _, list in ipairs({ s.slantFill or {}, s.bandSlant or {} }) do
        for _, tex in pairs(list) do
            tex:SetTexture(WHITE)
            tex:SetTexCoord(0, 1, 0, 1)
            for i = 1, 4 do tex:SetVertexOffset(i, 0, 0) end
        end
    end
end

function Style.GetShell(frame) return shellOf[frame] end

-- Hides a whole shell (border, band, shadow, background, caps and glow) while
-- another addon draws the frame's edge itself. The frame keeps its border size,
-- so everything laid out inside the border stays where it was.
function Style.HideShell(s, hidden)
    if not s then return end
    hidden = hidden == true
    if (s.hiddenWhole == true) == hidden then return end
    s.hiddenWhole = hidden or nil
    s:SetShown(not hidden)
end

-- Puts a shell back under its frame, and its corner caps back over it, after
-- the frame's level changed: the client doesn't keep a child below its parent
-- once the parent's level moves, and the background then drew over the
-- frame's contents.
function Style.LevelShell(frame)
    local s = shellOf[frame]
    if not s then return end
    local level = frame:GetFrameLevel()
    s:SetFrameLevel(math.max(0, level - 1))
    if s.over then s.over:SetFrameLevel(level + 10) end
end
-- Every shell created (the login reveal looks for the visible ones).
function Style.Shells() return pairs(shells) end

-- A shell's border thickness in screen pixels: its own (a number, or a
-- function of the general one), else the general setting.
local function shellBorderPx(s)
    -- Another addon can leave the setting empty; the math below needs a number.
    local g = shellLook(s).borderPx
    if type(g) ~= "number" then g = DUI.DB.GENERAL_DEFAULTS.borderPx end
    local own = s and s.opts.borderPx
    if type(own) == "function" then return own(g) end
    return own or g
end

function Style.BorderPx(frame) return shellBorderPx(shellOf[frame]) end

-- Recolors a shell's outline and heavy band (nil restores normal). For a
-- highlight such as aggro. Only repaints on an actual change, compared by
-- value (the same color in a new table is no change).
local function sameColor(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end

-- The accent's pair in the form a shell takes ({ lo, hi }), one table per pair.
-- A custom gradient of three or more colors also hands its stops along, so a
-- border's top and bottom run through every one (edge.paint below). Daylight's
-- own sweep keeps its two-color border shape even when softened.
local shellPair = {}
local edge = {}   -- a border edge's stop pieces (filled in by putColor's helpers below)
local function accentShellPair(lo, hi)
    local stops = nil
    if accentKey() ~= "gradient" then stops = Style.AccentStops() end
    if shellPair[1] ~= lo or shellPair[2] ~= hi or shellPair.stops ~= stops then
        shellPair = { lo, hi, stops = stops }
    end
    return shellPair
end

-- Every color between two ends, when they are the accent's own (the same
-- tables) and it has three or more; else nil. The lit border and the halo
-- around it both ask here, so they run through the same colors.
function Style.StopsBetween(lo, hi)
    local alo, ahi = Style.AccentPair()
    if not alo or lo ~= alo or hi ~= ahi then return nil end
    return accentShellPair(alo, ahi).stops
end

-- pair: optional { lo, hi } ({ r, g, b } each) for the outline to sweep across,
-- left to right, instead of the single border color.
function Style.SetShellColors(s, border, band, pair)
    local old = s.opts.borderPair
    local samePair = old == pair or (type(old) == "table" and type(pair) == "table"
        and sameColor(old[1], pair[1]) and sameColor(old[2], pair[2]))
    if samePair and sameColor(s.opts.borderColor, border) and sameColor(s.opts.bandColor, band) then return end
    s.opts.borderColor, s.opts.bandColor, s.opts.borderPair = border, band, pair
    -- Colors only, nothing moves (a full layout was about 100 calls, and threat
    -- recolors every frame and plate).
    Style.PaintShellColors(s)
end

-- A shell lit in the accent (a hovered or selected thing): the border in the
-- accent, its outline sweeping along a gradient accent. bandK (optional) dims
-- the band's accent to that share, otherwise the band stays normal.
function Style.LightShell(s, bandK)
    local r, g, b = Style.Accent()
    local band = type(bandK) == "number" and { r * bandK, g * bandK, b * bandK } or nil
    local lo, hi = nil, nil
    if CreateColor then lo, hi = Style.AccentPair() end
    Style.SetShellColors(s, { r, g, b }, band, lo and accentShellPair(lo, hi) or nil)
end

-- Same, from a secret boolean: the client picks the color per piece. border
-- and band are the highlight colors; false gives the normal ones. The four
-- color objects are kept on the shell until one of them changes.
local function boolColors(s, border, band, a)
    local c = s.boolColors
    local nb, nd = Style.RestColors(s)
    local Gilt = DUI.Gilt
    if Gilt then
        -- The client colors the gray art here, so "no" has to turn it bronze again.
        if s.giltLevel == "line" and Gilt.IsMetal(nb) then nb = Gilt.ON_GRAY end
        if s.giltLevel == "rim" then
            nb, nd = Style.BORDER, Gilt.RimColor(nil, nil, nb, nd)
            if Gilt.IsMetal(nd) then nd = Gilt.ON_GRAY end
        end
    end
    if c and c.a == a and c.b1 == border[1] and c.b2 == border[2] and c.b3 == border[3]
       and c.d1 == band[1] and c.d2 == band[2] and c.d3 == band[3] and c.nb == nb and c.nd == nd then
        return c
    end
    c = { a = a, b1 = border[1], b2 = border[2], b3 = border[3], d1 = band[1], d2 = band[2], d3 = band[3], nb = nb, nd = nd,
          onB = CreateColor(border[1], border[2], border[3], a), offB = CreateColor(nb[1], nb[2], nb[3], a),
          onD = CreateColor(band[1], band[2], band[3], a), offD = CreateColor(nd[1], nd[2], nd[3], a) }
    s.boolColors = c
    return c
end

local function eachFromBoolean(list, flag, on, off)
    for _, tex in pairs(list) do
        if tex.SetVertexColorFromBoolean then tex:SetVertexColorFromBoolean(flag, on, off) end
    end
end

-- A lit border's resting colors as color objects: each side's end of the
-- glow, and their middle for the top and bottom (the client's pick is one
-- color per piece, so a swept edge rests in the middle while the flag stands).
local function litBool(s, lo, hi)
    local c = s.litBool
    if c and c[1] == lo[1] and c[2] == lo[2] and c[3] == lo[3] and c[4] == hi[1] and c[5] == hi[2] and c[6] == hi[3] then
        return c
    end
    c = { lo[1], lo[2], lo[3], hi[1], hi[2], hi[3],
          lo = CreateColor(lo[1], lo[2], lo[3], 1), hi = CreateColor(hi[1], hi[2], hi[3], 1),
          mid = CreateColor((lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2, 1) }
    s.litBool = c
    return c
end

local function eachLitFromBoolean(list, flag, on, lit)
    for key, tex in pairs(list) do
        if tex.SetVertexColorFromBoolean then
            local off = lit.mid
            if key ~= "TOP" and key ~= "BOTTOM" then
                off = (key == "left" or string.find(key, "LEFT")) and lit.lo or lit.hi
            end
            tex:SetVertexColorFromBoolean(flag, on, off)
        end
    end
end

function Style.ShellColorsFromBoolean(s, flag, border, band)
    local Gilt = DUI.Gilt
    if Gilt and s.giltLevel then
        Gilt.Dress(s, true)
        Gilt.DressSlant(s, true)
        if s.giltLevel == "rim" then border, band = Style.BORDER, Gilt.RimColor(border, band) end
    end
    -- The client picks one color per piece here, so the edges' stop pieces
    -- step aside for the edges themselves until the next paint.
    edge.off(s.border.TOP); edge.off(s.border.BOTTOM)
    edge.off(s.band.TOP); edge.off(s.band.BOTTOM)
    local c = boolColors(s, border, band, shellLook(s).borderAlpha)
    local Glow = DUI.ShellGlow
    local lo, hi
    if Glow and CreateColor then lo, hi = Glow.Lit(s) end
    if lo then
        -- The border glow lights the border: false gives the light back.
        local lit = litBool(s, lo, hi)
        eachLitFromBoolean(s.border, flag, c.onB, lit)
        eachLitFromBoolean(s.slantFill, flag, c.onB, lit)
        eachLitFromBoolean(s.lineSlant, flag, c.onB, lit)
        eachLitFromBoolean(s.band, flag, c.onD, lit)
        eachLitFromBoolean(s.bandCap, flag, c.onD, lit)
        eachLitFromBoolean(s.bandSlant, flag, c.onD, lit)
    else
        eachFromBoolean(s.border, flag, c.onB, c.offB)
        eachFromBoolean(s.slantFill, flag, c.onB, c.offB)
        eachFromBoolean(s.lineSlant, flag, c.onB, c.offB)
        eachFromBoolean(s.band, flag, c.onD, c.offD)
        eachFromBoolean(s.bandCap, flag, c.onD, c.offD)
        eachFromBoolean(s.bandSlant, flag, c.onD, c.offD)
    end
    if s.glow then Glow.FromBoolean(s, flag, border) end
end

-- opts.heavyMinPx: a shell's own minimum for a heavy border (a thin bar's band
-- and lines need more room than a frame's).
function Style.IsHeavy(s)
    return shellLook(s).heavyBorder ~= false and not s.opts.flat
        and shellBorderPx(s) >= (s.opts.heavyMinPx or Style.HEAVY_MIN_PX)
end

-- Clears a corner piece inside radius r around the curve's center, which
-- sits R in from the corner on both axes. r <= 0 leaves it whole.
local function hole(s, tex, key, R, r)
    s.holes = s.holes or {}
    local h = s.holes[tex]
    if r <= 0 then
        if h and h.added then
            tex:RemoveMaskTexture(h)
            h.added = false
        end
        return
    end
    if not h then
        h = s:CreateMaskTexture()
        -- Solid outside its own square. The mask covers only the inner curve, and
        -- clamped, the clear pixels where the curve touches the mask's edge ran on
        -- across the border: a see-through strip at each end of a round corner.
        h:SetTexture(HOLE[key], "CLAMPTOWHITE", "CLAMPTOWHITE")
        s.holes[tex] = h
    end
    local sign = FILLET_SIGN[key]
    h:ClearAllPoints()
    h:SetSize(r, r)
    h:SetPoint(OPPOSITE[key], s, key, sign[1] * R, sign[2] * R)
    if not h.added then
        tex:AddMaskTexture(h)
        h.added = true
    end
end

-- A ring corner drawn around a rounded border: a solid quarter disc, cleared
-- inside radius r around the curve's center (the piece's inner corner), so it
-- hugs the border's curve. With r <= 0, a plain square piece in `file` instead.
local ringHoles = setmetatable({}, { __mode = "k" })
function Style.RingCorner(tex, key, r, file)
    local h = ringHoles[tex]
    if r <= 0 then
        tex:SetTexture(file)
        tex:SetTexCoord(0, 1, 0, 1)
        if h and h.added then
            tex:RemoveMaskTexture(h)
            h.added = false
        end
        return
    end
    tex:SetTexture(CORNER, "CLAMP", "CLAMP")
    tex:SetTexCoord(unpack(CORNER_COORDS[key]))
    if not h then
        h = tex:GetParent():CreateMaskTexture()
        h:SetTexture(HOLE[key], "CLAMPTOWHITE", "CLAMPTOWHITE")
        ringHoles[tex] = h
    end
    h:ClearAllPoints()
    h:SetSize(r, r)
    h:SetPoint(OPPOSITE[key], tex, OPPOSITE[key], 0, 0)
    if not h.added then
        tex:AddMaskTexture(h)
        h.added = true
    end
end

-- A shell piece's color: plain, or its share of a sweep (the pair's ends
-- across the top and bottom, one end's color on each side).
local BLACK = { 0, 0, 0 }

-- A shadow's two fade colors (full and none), shared by every shell with the
-- same color table and strength, since the game's color objects are heavy.
-- color nil means black. Never modified.
local shadowColors = setmetatable({}, { __mode = "k" })
function Style.ShadowColors(color, a)
    color = color or BLACK
    local byA = shadowColors[color]
    if not byA then
        byA = {}
        shadowColors[color] = byA
    end
    local pair = byA[a]
    if not pair then
        pair = { CreateColor(color[1], color[2], color[3], a), CreateColor(color[1], color[2], color[3], 0) }
        byA[a] = pair
    end
    return pair[1], pair[2]
end

-- Resting colors: what a shell's outline, heavy band and shadow wear while
-- nothing lights it, from its look's Border color and Shadow color (General's,
-- or a section's own). "shell" and "black" keep the look's own colors. A picked
-- color goes on the outline and, darker, on the band; the accent's outline also
-- runs along a gradient accent. Read at paint time, so an accent change or
-- another character's class shows at the next paint.
Style.BAND_K = 0.7
-- One table per look and slot, replaced only when its numbers change, so the
-- caches keyed by a color table (ShadowColors, the secret-flag colors) stay
-- right and a repaint makes no garbage.
local restKept = setmetatable({}, { __mode = "k" })
local function kept(owner, slot, r, g, b)
    local t = restKept[owner]
    if not t then
        t = {}
        restKept[owner] = t
    end
    local c = t[slot]
    if not (c and c[1] == r and c[2] == g and c[3] == b) then
        c = { r, g, b }
        t[slot] = c
    end
    return c
end

local function toneOf(mode, custom, accent)
    if mode == "accent" then
        if accent then return accent[1], accent[2], accent[3] end
        return Style.Accent()
    end
    if mode == "class" then
        local _, token = UnitClass("player")
        if isSecret(token) or token == nil then return nil end
        return Style.ClassColor(token)
    end
    if mode == "custom" and type(custom) == "table" and type(custom[1]) == "number"
       and type(custom[2]) == "number" and type(custom[3]) == "number" then
        return custom[1], custom[2], custom[3]
    end
end

-- look: a look table (Style.LookOf), nil for General's. heavy: the shell draws
-- a band. Returns border, band, shadow ({ r, g, b } each, never to be written
-- into) and the outline's sweep pair, or nil.
function Style.RestColorsOf(look, heavy)
    if type(look) ~= "table" then look = general() end
    if type(look) ~= "table" then return Style.BORDER, Style.BAND, BLACK, nil end
    local border, band, pair = Style.BORDER, Style.BAND, nil
    local own, mid = look.accentPair, nil
    if type(own) == "table" then
        local lo, hi = own[1], own[2]
        mid = { (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2 }
    else
        own = nil
    end
    local r, g, b = toneOf(look.borderColor, look.borderCustom, mid)
    if r then
        border = kept(look, "border", r, g, b)
        if heavy then
            local k = Style.BAND_K
            band = kept(look, "band", r * k, g * k, b * k)
        end
        if look.borderColor == "accent" and CreateColor ~= nil then
            if own then
                if not sameColor(own[1], own[2]) then pair = own end
            else
                local lo, hi = Style.AccentPair()
                if lo then pair = accentShellPair(lo, hi) end
            end
        end
    end
    local shadow = BLACK
    r, g, b = toneOf(look.shadowColor, look.shadowCustom, mid)
    if r then shadow = kept(look, "shadow", r, g, b) end
    return border, band, shadow, pair
end

-- A shell's resting colors. A piece with a border of its own (a unit frame's
-- own border and shadow) names the table its colors come from in opts.colorsFrom.
function Style.RestColors(s)
    local look = s and s.opts and s.opts.colorsFrom or shellLook(s)
    local border, band, shadow, pair = Style.RestColorsOf(look, s ~= nil and Style.IsHeavy(s))
    -- The Classic theme: a border with no band is the metal itself.
    local level = s and s.giltLevel
    if (level == "line" or level == "thin") and border == Style.BORDER then border = Style.BAND end
    return border, band, shadow, pair
end

-- A two-color gradient on a texture with no new color objects: the client's
-- CreateColor copies ColorMixin (about 2 KB), so a gradient painted on every
-- refill or bar update made heaps of garbage and the game stalled to clear it.
-- Each texture keeps its own two colors and only their values change.
local gradientColors = setmetatable({}, { __mode = "k" })
function Style.Gradient(tex, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    local pair = gradientColors[tex]
    if not pair then
        pair = { CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2) }
        gradientColors[tex] = pair
    else
        local lo, hi = pair[1], pair[2]
        lo.r, lo.g, lo.b, lo.a = r1, g1, b1, a1
        hi.r, hi.g, hi.b, hi.a = r2, g2, b2, a2
    end
    tex:SetGradient(orientation, pair[1], pair[2])
end

-- A sweep's two ends as colors at alpha a, cached on the sweep table per alpha
-- (checked against its numbers, since a caller may refill its pair) so a
-- repaint creates none.
local function sweepColors(sweep, a)
    local p, q = sweep[1], sweep[2]
    local byA = sweep.colors
    if not byA then
        byA = {}
        sweep.colors = byA
    end
    local c = byA[a]
    if not (c and c[3] == p[1] and c[4] == p[2] and c[5] == p[3] and c[6] == q[1] and c[7] == q[2] and c[8] == q[3]) then
        c = { CreateColor(p[1], p[2], p[3], a), CreateColor(q[1], q[2], q[3], a), p[1], p[2], p[3], q[1], q[2], q[3] }
        byA[a] = c
    end
    return c[1], c[2]
end

-- A border's top or bottom along a sweep of three or more colors. A texture's
-- gradient has only two ends, so pieces are laid over the edge, each a quarter
-- of it with its own two-color gradient, as a bar's stops are (Style.PaintBarStops):
-- three and five colors land exactly on the quarters, four are read there. The
-- edge itself goes clear under them and they copy its clip, cut corner and
-- visibility. Made the first time an edge needs them, so a shell on any other
-- accent makes none.
edge.of, edge.PIECES = setmetatable({}, { __mode = "k" }), 4

function edge.pin(t, tex, halves, i)
    local function at(x)
        if x == 0 then return tex, "LEFT" end
        if x == 1 then return tex, "RIGHT" end
        if x == 0.5 then return tex, "CENTER" end
        return x < 0.5 and halves[1] or halves[2], "CENTER"
    end
    local a, ap = at((i - 1) / edge.PIECES)
    local b, bp = at(i / edge.PIECES)
    t:ClearAllPoints()
    t:SetPoint("TOP", tex, "TOP")
    t:SetPoint("BOTTOM", tex, "BOTTOM")
    t:SetPoint("LEFT", a, ap)
    t:SetPoint("RIGHT", b, bp)
end

-- file, coords: the edge's own art (a halo's strip); a border's is plain.
function edge.build(tex, file, coords)
    local e = edge.of[tex]
    if e then return e end
    local parent = tex:GetParent()
    local layer, sub = tex:GetDrawLayer()
    e = { pieces = {}, halves = {} }
    -- Only anchors: hidden regions are still laid out.
    for i = 1, 2 do
        local h = parent:CreateTexture()
        h:Hide()
        e.halves[i] = h
    end
    e.halves[1]:SetPoint("TOPLEFT", tex, "TOPLEFT")
    e.halves[1]:SetPoint("BOTTOMRIGHT", tex, "BOTTOM")
    e.halves[2]:SetPoint("TOPLEFT", tex, "TOP")
    e.halves[2]:SetPoint("BOTTOMRIGHT", tex, "BOTTOMRIGHT")
    for i = 1, edge.PIECES do
        local t = parent:CreateTexture(nil, layer, nil, sub)
        if file then
            t:SetTexture(file, "CLAMP", "CLAMP")
            t:SetTexCoord(unpack(coords))
        else
            t:SetTexture(WHITE)
        end
        t:Hide()
        edge.pin(t, tex, e.halves, i)
        -- An angled end's masks, now and at every layout.
        Style.ClipLike(t, tex)
        e.pieces[i] = t
    end
    -- A cut bottom-right corner (tooltip cards) cuts the bottom's last piece too.
    local frame = parent.GetParent and parent:GetParent()
    if frame and Style.GetCut(frame) > 0 then Style.CutCorner(frame, Style.GetCut(frame), unpack(e.pieces)) end
    edge.of[tex] = e
    return e
end

-- The pieces show while the edge does, painted along stops at alpha a.
function edge.paint(tex, stops, a, file, coords)
    local e = edge.build(tex, file, coords)
    tex:SetVertexColor(1, 1, 1, 0)
    local shown = tex:IsShown()
    for i, t in ipairs(e.pieces) do
        local r1, g1, b1 = Style.StopsAt(stops, (i - 1) / edge.PIECES)
        local r2, g2, b2 = Style.StopsAt(stops, i / edge.PIECES)
        t:SetVertexColor(1, 1, 1, a)
        Style.Gradient(t, "HORIZONTAL", r1, g1, b1, a, r2, g2, b2, a)
        t:SetShown(shown)
    end
    e.on = true
    return e.pieces
end

-- Back to the edge's own color (another color was painted on it). A layout can
-- show put-away pieces again (a shell style's hidden groups), so those go too.
-- True when pieces were put away.
function edge.off(tex)
    local e = edge.of[tex]
    if not (e and (e.on or e.pieces[1]:IsShown())) then return false end
    e.on = nil
    for _, t in ipairs(e.pieces) do t:Hide() end
    return true
end

-- The same split for a glow's halo (ShellGlow.lua). PaintEdge returns the
-- pieces, and whether this call made them.
function Style.PaintEdge(tex, stops, a, file, coords)
    local made = edge.of[tex] == nil
    return edge.paint(tex, stops, a, file, coords), made
end
Style.JoinEdge = edge.off

-- Shows or hides a texture with the pieces laid over it, if it has any.
function Style.ShowEdge(tex, shown)
    tex:SetShown(shown)
    local e = edge.of[tex]
    if not e then return end
    for _, t in ipairs(e.pieces) do t:SetShown(shown and e.on == true) end
end

-- The pieces of an edge, for code that hides or cuts the edge with them (a
-- shell style's hidden groups).
function Style.EdgePieces(tex)
    local e = tex and edge.of[tex]
    return e and e.pieces or nil
end

-- The same, only while they draw the edge.
function Style.SplitPieces(tex)
    local e = edge.of[tex]
    return e and e.on and e.pieces or nil
end

local function putColor(tex, key, r, g2, b2, a2, sweep)
    local stops = sweep and sweep.stops
    if key == "TOP" or key == "BOTTOM" then
        -- Not on a small icon's lean shell: the client builds those in aura
        -- buttons that take no new textures while auras are secret.
        local parent = stops and tex:GetParent()
        if stops and tex.SetGradient and not (parent and parent.lean) then
            edge.paint(tex, stops, a2)
            return
        end
        edge.off(tex)
    end
    if sweep and tex.SetGradient then
        local p, q = sweep[1], sweep[2]
        if key == "TOP" or key == "BOTTOM" then
            tex:SetVertexColor(1, 1, 1, a2)
            tex:SetGradient("HORIZONTAL", sweepColors(sweep, a2))
            return
        end
        local e = (key == "left" or string.find(key, "LEFT")) and p or q
        tex:SetVertexColor(e[1], e[2], e[3], a2)
        return
    end
    tex:SetVertexColor(r, g2, b2, a2)
end

-- noBorder: the shell keeps its shadow but draws no border (something else,
-- such as a dispel-colored edge, acts as the border).
local function shellAlpha(s, g)
    return s.opts.noBorder and 0 or s.opts.borderAlpha or g.borderAlpha
end

-- Sets only the outline's and band's colors, no layout: the outline's pieces
-- (corners, edges, fillets, the angled end's strips and inner line) in the
-- border color, the band's in the band color.
-- With the gradient window border option, the colored layer (the band when
-- heavy, otherwise the outline) sweeps along a gradient accent (Daylight's
-- blue to orange, or the class pair). Top and bottom run across, and each
-- side's pieces take the sweep's end on that side. A highlight color on the
-- shell wins over it. A shell's own pair (borderPair, e.g. a tooltip's class
-- gradient) sweeps its outline the same way, over its borderColor. sweep is
-- the pair, or false.
-- The outline's and band's sweeps for a shell (each a pair, or false/nil) and
-- its border alpha, shared by the shell itself and a join painted with it.
-- restPair: the resting color's own sweep (an accent border on a gradient accent).
local function shellSweeps(s, g, restPair)
    local opts = s.opts
    local lo, hi
    local ownPair = type(g.accentPair) == "table" and g.accentPair or nil
    if g.gradientBorder and CreateColor ~= nil then
        if ownPair then lo, hi = ownPair[1], ownPair[2] else lo, hi = Style.AccentPair() end
    end
    local pair = lo and (ownPair or accentShellPair(lo, hi))
    local heavy = Style.IsHeavy(s)
    local own = CreateColor ~= nil and opts.borderPair or nil
    local sweepBorder = own or (not opts.borderColor and ((pair and not heavy and pair) or restPair))
    local sweepBand = pair and heavy and not opts.bandColor and pair
    return shellAlpha(s, g), sweepBorder, sweepBand
end

-- A shell's border alpha and its outline's and band's sweeps, as painted now.
function Style.ShellSweeps(s)
    local _, _, _, rp = Style.RestColors(s)
    return shellSweeps(s, shellLook(s), rp)
end

function Style.PaintShellColors(s)
    local g = shellLook(s)
    local opts = s.opts
    local rb, rd, _, rp = Style.RestColors(s)
    local ba, sweepBorder, sweepBand = shellSweeps(s, g, rp)
    local bc, dc = opts.borderColor or rb, opts.bandColor or rd
    -- With the border glow on, the border itself is the light: every layer in
    -- the glow's two colors at full strength, until a highlight takes over.
    -- (Not with Light the border off: Glow.Lit gives nothing then.)
    local Glow = DUI.ShellGlow
    local lo, hi
    if Glow then lo, hi = Glow.Lit(s) end
    if lo then
        local pair = false
        if lo ~= hi and CreateColor ~= nil then
            pair = s.litPair or {}
            s.litPair = pair
            pair[1], pair[2] = lo, hi
            pair.stops = Style.StopsBetween(lo, hi)
        end
        bc, dc, sweepBorder, sweepBand = lo, lo, pair, pair
        if ba > 0 then ba = 1 end
    end
    -- (The heavy band's pale top line would lie over the light.)
    if s.lit and s.litShown ~= nil then s.lit:SetShown(s.litShown and not lo) end
    -- The Classic theme's art: as painted while the border is at rest, its gray
    -- twin under any other color.
    local Gilt, level = DUI.Gilt, s.giltLevel
    local metal = false
    if level == "rim" then
        if not lo then dc = Gilt.RimColor(opts.borderColor, opts.bandColor, rb, rd) end
        bc, sweepBand, sweepBorder = Style.BORDER, sweepBand or sweepBorder, false
    end
    local r, g2, b = bc[1], bc[2], bc[3]
    if Gilt then
        if level == "rim" then metal = not sweepBand and Gilt.IsMetal(dc)
        elseif level == "line" then metal = not sweepBorder and Gilt.IsMetal(bc) end
        Gilt.Dress(s, not metal)
        Gilt.DressSlant(s, not metal)
    end
    if metal and level == "line" then r, g2, b = 1, 1, 1 end
    for key, tex in pairs(s.border) do putColor(tex, key, r, g2, b, ba, sweepBorder) end
    for key, tex in pairs(s.fillet) do putColor(tex, key, r, g2, b, ba, sweepBorder) end
    for side, tex in pairs(s.slantFill) do putColor(tex, side, r, g2, b, ba, sweepBorder) end
    r, g2, b = bc[1], bc[2], bc[3]
    for side, tex in pairs(s.lineSlant) do putColor(tex, side, r, g2, b, ba, sweepBorder) end
    local cut = s.cutEdge
    if cut then putColor(cut.outline, "BOTTOMRIGHT", r, g2, b, ba, sweepBorder) end
    r, g2, b = dc[1], dc[2], dc[3]
    if metal and level == "rim" then r, g2, b = 1, 1, 1 end
    for key, tex in pairs(s.band) do putColor(tex, key, r, g2, b, ba, sweepBand) end
    for key, tex in pairs(s.bandCap) do putColor(tex, key, r, g2, b, ba, sweepBand) end
    for side, tex in pairs(s.bandSlant) do putColor(tex, side, r, g2, b, ba, sweepBand) end
    r, g2, b = dc[1], dc[2], dc[3]
    if Gilt and level then Gilt.DressSplit(s) end
    if cut then putColor(cut.band, "BOTTOMRIGHT", r, g2, b, ba, sweepBand) end
    if s.join then Style.PaintJoin(s.join, s) end
    -- The glow turns with the border: a highlight shows on it too. Painting the
    -- shell drops a secret flag's colors, the border's and the glow's alike.
    if s.glow then
        Glow.ClearBoolean(s)
        Glow.Paint(s)
    end
    -- opts.onPaint(s): its owner's own colors on pieces of the border (a roll
    -- card's quality corners), put back after every paint of the shell.
    if opts.onPaint then opts.onPaint(s) end
end

-- The shadow's color and strength alone, no layout (a Shadow color change).
function Style.PaintShadow(s)
    local sh = s and s.shadow
    if not (sh and sh.TOP) then return end
    local a = s.opts.shadowAlpha or shellLook(s).shadowAlpha
    local sc = s.opts.shadowColor or select(3, Style.RestColors(s))
    for _, key in ipairs(CORNER_KEYS) do sh[key]:SetVertexColor(sc[1], sc[2], sc[3], a) end
    local full, none = Style.ShadowColors(sc, a)
    sh.TOP:SetGradient("VERTICAL", full, none)
    sh.BOTTOM:SetGradient("VERTICAL", none, full)
    sh.LEFT:SetGradient("HORIZONTAL", none, full)
    sh.RIGHT:SetGradient("HORIZONTAL", full, none)
    if s.join then Style.PaintJoin(s.join, s) end
    if s.glow then DUI.ShellGlow.Paint(s) end
end

-- A join: pieces another frame lays into a shell's own border layers, so a
-- shape drawn there (a portrait's ring) merges with the border instead of
-- lying over it. The outline sits with the shell's outline, the shadow with
-- its shadow, the band just above the shell's band and lit line, so the
-- frame's own strips never cross it. The owner sets the art, sizes and points.
function Style.ShellJoin(frame)
    local s = shellOf[frame]
    if not s or s.lean then return nil end
    if s.join then return s.join end
    local j = {
        outline = s:CreateTexture(nil, "BORDER", nil, 0),
        band = s:CreateTexture(nil, "BORDER", nil, 3),
        shadow = s:CreateTexture(nil, "BACKGROUND", nil, -8),
    }
    j.outline:Hide(); j.band:Hide(); j.shadow:Hide()
    s.join = j
    Style.PaintJoin(j, s)
    return j
end

-- Paints a join-shaped set (outline, band, shadow, side, color) with shell
-- s's colors, wherever its textures live. side ("left" or "right") picks the
-- end of a border sweep it takes. The band's own color (aggro) wins, then a
-- highlight or sweep on the shell, else the shell's band color. Optional
-- outlines and bands (lists) are more pieces of the frame's own border.
function Style.PaintJoin(j, s)
    local g = shellLook(s)
    local opts = s.opts
    local rb, rd, rs, rp = Style.RestColors(s)
    local ba, sweepBorder, sweepBand = shellSweeps(s, g, rp)
    local side = j.side or "left"
    local bc = opts.borderColor or rb
    local dc = opts.bandColor or rd
    -- The Classic theme's ring art (j.gilt, its name): bronze at rest, its gray twin
    -- under a color, on the layer that shows the metal.
    local Gilt, level = DUI.Gilt, s.giltLevel
    local art = level and j.gilt or nil
    if level == "rim" then
        bc, dc = Style.BORDER, Gilt.RimColor(opts.borderColor, opts.bandColor, rb, rd)
        sweepBand, sweepBorder = sweepBand or sweepBorder, false
    end
    local Glow = DUI.ShellGlow
    local highlit = opts.borderColor or opts.bandColor or opts.borderPair
    -- Pieces of the frame's own border around the join (fillets where it meets
    -- the bar's edges): the shell's colors, never aggro's. Lit with the frame
    -- by the border glow, in this end's color.
    local flo, fhi
    if Glow then flo, fhi = Glow.Lit(s) end
    if flo then
        local e = side == "right" and fhi or flo
        local fa = ba > 0 and 1 or 0
        for _, t in ipairs(j.outlines or {}) do t:SetVertexColor(e[1], e[2], e[3], fa) end
        for _, t in ipairs(j.bands or {}) do t:SetVertexColor(e[1], e[2], e[3], fa) end
    else
        for _, t in ipairs(j.outlines or {}) do putColor(t, side, bc[1], bc[2], bc[3], ba, sweepBorder) end
        for _, t in ipairs(j.bands or {}) do putColor(t, side, dc[1], dc[2], dc[3], ba, sweepBand) end
    end
    -- The ring itself, lit by its own Border glow (the portrait's menu): a
    -- ring on its own sweeps the two colors across itself (j.sweep), one set
    -- into a frame takes its end's color so it meets the frame's lit border.
    -- With Light the border off it keeps the border's colors.
    local spec = Glow and Glow.OfJoin(j, s)
    local lo, hi
    if spec and spec.lit and not highlit then lo, hi = Glow.Colors(spec, s, j.glowOver) end
    j.litNow = lo and true or false
    local la = ba > 0 and 1 or 0
    local function paintLit(t)
        if j.sweep then
            Glow.PaintOne(t, lo, hi, la)
        else
            local e = side == "right" and hi or lo
            t:SetVertexColor(e[1], e[2], e[3], la)
        end
    end
    if art and level ~= "rim" then
        local metal = not lo and not sweepBorder and Gilt.IsMetal(bc)
        j.outline:SetTexture(Gilt.File(art, not metal))
        if metal then bc = { 1, 1, 1 } end
    end
    if lo then paintLit(j.outline) else putColor(j.outline, side, bc[1], bc[2], bc[3], ba, sweepBorder) end
    local c = j.color or opts.bandColor
    -- j.rings: more of the ring's own band (painted with it, aggro too).
    local function paintBand(t)
        if type(j.flag) ~= "nil" and j.boolColors and t.SetVertexColorFromBoolean then
            -- A secret answer: the client keeps picking the color.
            t:SetVertexColorFromBoolean(j.flag, j.boolColors.on, j.boolColors.off)
        elseif c then
            t:SetVertexColor(c[1], c[2], c[3], ba)
        elseif lo then
            paintLit(t)
        elseif sweepBand then
            putColor(t, side, 1, 1, 1, ba, sweepBand)
        else
            -- The frame's band is one flat color, so the ring's is too.
            t:SetVertexColor(dc[1], dc[2], dc[3], ba)
        end
    end
    if art and level == "rim" then
        local metal = type(j.flag) == "nil" and not c and not lo and not sweepBand and Gilt.IsMetal(dc)
        local flat = dc
        if metal then dc = { 1, 1, 1 } end
        j.band:SetTexture(Gilt.File(art, not metal))
        paintBand(j.band)
        for _, t in ipairs(j.rings or {}) do
            t:SetTexture(Gilt.File(art, not metal))
            paintBand(t)
        end
        dc = flat
    else
        paintBand(j.band)
        for _, t in ipairs(j.rings or {}) do paintBand(t) end
    end
    local sc = opts.shadowColor or rs
    j.shadow:SetVertexColor(sc[1], sc[2], sc[3], (opts.shadowAlpha or g.shadowAlpha) * (j.shadowK or 1))
    if j.glowOn then
        -- Neon's core line: white, then the ring's own colored layer over all
        -- but its outer pixel (Socket's placeGlow).
        for _, t in ipairs({ j.coreCover, j.coreUnder }) do
            if t then
                if j.coreHeavy then paintBand(t)
                elseif lo then paintLit(t)
                else putColor(t, side, bc[1], bc[2], bc[3], ba, sweepBorder) end
            end
        end
        Style.PaintJoinGlow(j, s)
    end
end

-- A join's glow (a portrait's ring) in its side's end of the glow's colors.
-- Match the border follows the ring's aggro band too; a secret flag lets the
-- client pick between the aggro color and the glow's own.
function Style.PaintJoinGlow(j, s)
    local Glow = DUI.ShellGlow
    local spec = Glow and Glow.OfJoin(j, s)
    if not (spec and j.glow) then return end
    local over = j.glowOver
    local lo, hi = Glow.Colors(spec, s, over)
    local c = j.side == "right" and hi or lo
    -- A color its owner lights it in for now wins over aggro and a flag.
    local border = spec.color == "border" and over == nil
    local aggro = border and j.color
    if aggro then c = j.color end
    local function paint(t, a)
        t:SetBlendMode(spec.blend)
        if j.sweep and not aggro and type(j.flag) == "nil" then
            -- A ring on its own: its light sweeps across it like its band.
            Glow.PaintOne(t, lo, hi, a)
        elseif border and type(j.flag) ~= "nil" and t.SetVertexColorFromBoolean and j.boolColors then
            local b = j.glowBool
            local on = j.boolColors
            if not (b and b.a == a and b.c == c and b.r == c[1] and b.g == c[2] and b.b == c[3]
                    and b.on1 == on[1] and b.on2 == on[2] and b.on3 == on[3]) then
                b = { a = a, c = c, r = c[1], g = c[2], b = c[3], on1 = on[1], on2 = on[2], on3 = on[3],
                      on = CreateColor(on[1], on[2], on[3], a), off = CreateColor(c[1], c[2], c[3], a) }
                j.glowBool = b
            end
            t:SetVertexColorFromBoolean(j.flag, b.on, b.off)
        else
            t:SetVertexColor(c[1], c[2], c[3], a)
        end
    end
    paint(j.glow, spec.a)
    if spec.tight > 0 then paint(j.glowTight, spec.tight) end
    j.core:SetVertexColor(1, 1, 1, spec.core)
end

-- The join's band in its own color ({ r, g, b }), or nil to hand it back to the
-- shell's colors. The shell's own border is never touched.
function Style.SetJoinBand(j, s, color)
    j.color, j.flag = color, nil
    Style.PaintJoin(j, s)
end

-- The same from a secret flag: the client picks the color, false = the band's
-- normal color. The two color objects are kept until the color or alpha moves.
function Style.JoinBandFromBoolean(j, s, flag, color)
    if not j.band.SetVertexColorFromBoolean then return end
    local a = shellAlpha(s, shellLook(s))
    local c = j.boolColors
    local _, nd = Style.RestColors(s)
    -- A lit ring rests in its light (its end's color, or the middle of a sweep).
    local Glow = DUI.ShellGlow
    local spec = Glow and Glow.OfJoin(j, s)
    local o = s.opts
    if spec and spec.lit and not (o.borderColor or o.bandColor or o.borderPair) then
        local lo, hi = Glow.Colors(spec, s, j.glowOver)
        local e = j.side == "right" and hi or lo
        if j.sweep then e = { (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2 } end
        local l = j.litRest
        if not (l and l[1] == e[1] and l[2] == e[2] and l[3] == e[3]) then
            l = { e[1], e[2], e[3] }
            j.litRest = l
        end
        nd = l
    end
    local Gilt = DUI.Gilt
    if Gilt and s.giltLevel == "rim" and j.gilt then
        j.band:SetTexture(Gilt.File(j.gilt, true))
        for _, t in ipairs(j.rings or {}) do t:SetTexture(Gilt.File(j.gilt, true)) end
        if Gilt.IsMetal(nd) then nd = Gilt.ON_GRAY end
    end
    if not (c and c.a == a and c[1] == color[1] and c[2] == color[2] and c[3] == color[3] and c.nd == nd) then
        c = { a = a, color[1], color[2], color[3], nd = nd,
              on = CreateColor(color[1], color[2], color[3], a), off = CreateColor(nd[1], nd[2], nd[3], a) }
        j.boolColors = c
    end
    j.color, j.flag = nil, flag
    j.band:SetVertexColorFromBoolean(flag, c.on, c.off)
    for _, t in ipairs(j.rings or {}) do
        if t.SetVertexColorFromBoolean then t:SetVertexColorFromBoolean(flag, c.on, c.off) end
    end
    if j.glowOn then
        if j.coreHeavy then
            for _, t in ipairs({ j.coreCover, j.coreUnder }) do
                if t and t.SetVertexColorFromBoolean then t:SetVertexColorFromBoolean(flag, c.on, c.off) end
            end
        end
        Style.PaintJoinGlow(j, s)
    end
end

-- A cut corner's own border (Style.CutShell): a line along the cut as thick as
-- the outline, in its color, and the band's line down its middle, both on the
-- path half the border in from the cut. They end inside the straight edges,
-- so the border runs on round the corner with no seam.
local function layoutCutEdge(s, size)
    local e = s.cutEdge
    if not e then return end
    local on = type(size) == "number" and size > 0
    e.outline:SetShown(on)
    e.band:SetShown(on and Style.IsHeavy(s))
    if not on then return end
    local T = DUI.Pixel.Px(s, shellBorderPx(s))
    local one = DUI.Pixel.Px(s, 1)
    local half = T / 2
    local reach = size + T / math.sqrt(2) - half
    for _, line in ipairs({ e.outline, e.band }) do
        line:SetStartPoint("BOTTOMRIGHT", s, -reach, half)
        line:SetEndPoint("BOTTOMRIGHT", s, -half, reach)
    end
    e.outline:SetThickness(T)
    e.band:SetThickness(math.max(0, T - 2 * one))
end

-- Is a corner piece at an angled (sharp) end?
local function sharpAt(angled, key) return angled[END_OF[key] or ""] == true end

-- Where the bottom (or top) shadow starts at an end: past the cut where it
-- meets that edge, else past the corner.
local function shadowFrom(angled, under, side, edge, E, cut, T)
    if not angled[side] then return E end
    return (leans(under, side) == (edge == "TOP")) and cut + T or T
end

-- The lit line's inset at an end: its own (e) at a square end, else where the
-- band's line crosses it (further in at an end leaning under).
local function litFrom(angled, under, side, e, inset, insetUnder)
    if not angled[side] then return e end
    return leans(under, side) and insetUnder or inset
end

-- A shell's background color. Windows (opts.window) and panels with a look of
-- their own (opts.look) take their section's opacity and color; other panels
-- (opts.panel) take General's color.
local function backOf(s)
    local o = s.opts
    local look = o.look or (type(o.window) == "string" and o.window) or nil
    local bgc = o.bgColor or ((o.window or o.panel or o.look) and Style.BackColor(look)) or Style.BACKGROUND
    local bgA = o.bgAlpha or ((o.window or o.look) and Style.BackAlpha(look)) or Style.BACKGROUND_ALPHA
    return bgc, bgA
end

function Style.PaintBack(s)
    local bgc, bgA = backOf(s)
    s.bg:SetColorTexture(bgc[1], bgc[2], bgc[3], bgA)
    for _, t in pairs(s.holeParts or {}) do t:SetColorTexture(bgc[1], bgc[2], bgc[3], bgA) end
end

-- A part of a window that something else gives its own background: the shell's
-- background leaves that area free, so the two don't add up to a solid one.
-- hole: nil (whole again) or { region, top = px the area starts below the region's
-- top, right, bottom = px of window past the region }. The background then ends at
-- the region's left, with strips above, below and right of it.
function Style.BackHole(s, hole)
    if s.hole == hole then return end
    s.hole = hole
    if hole and not s.holeParts then
        s.holeParts = {}
        for _, key in ipairs({ "top", "right", "bottom" }) do
            s.holeParts[key] = s:CreateTexture(nil, "BACKGROUND", nil, -7)
        end
    end
    Style.LayoutShell(s)
end

-- T: the border's thickness. A strip thinner than the border has nothing to fill.
function Style.LayoutHole(s, T)
    local parts, h = s.holeParts, s.hole
    if not parts then return end
    local on = h ~= nil and not s.opts.noBackground
    for _, t in pairs(parts) do t:ClearAllPoints() end
    parts.top:SetShown(on)
    parts.right:SetShown(on and h.right > T)
    parts.bottom:SetShown(on and h.bottom > T)
    if not on then return end
    local r = h.region
    s.bg:ClearAllPoints()
    s.bg:SetPoint("LEFT", s, "LEFT", T, 0)
    s.bg:SetPoint("TOPRIGHT", r, "TOPLEFT", 0, -h.top)
    s.bg:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
    parts.top:SetPoint("TOPLEFT", s, "TOPLEFT", T, -T)
    parts.top:SetPoint("TOPRIGHT", s, "TOPRIGHT", -T, -T)
    parts.top:SetPoint("BOTTOM", r, "TOP", 0, -h.top)
    parts.bottom:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", T, T)
    parts.bottom:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -T, T)
    parts.bottom:SetPoint("TOP", r, "BOTTOM", 0, 0)
    parts.right:SetPoint("TOPLEFT", r, "TOPRIGHT", 0, -h.top)
    parts.right:SetPoint("BOTTOMLEFT", r, "BOTTOMRIGHT", 0, 0)
    parts.right:SetPoint("RIGHT", s, "RIGHT", -T, 0)
end

-- How many shells were laid out since last asked (for profiling).
local layoutCount = 0
function Style.TakeLayoutCount()
    local n = layoutCount
    layoutCount = 0
    return n
end

-- Shell styles: other addons draw the shell their own way (API.md "Shell
-- styles"), picked in General (`shellStyle`). Daylight UI lays its own shell out as
-- always, then hides the pieces the style takes over and runs the style's
-- layout on a layer of the shell's own, so every option and every frame keeps
-- working and picking Daylight again brings everything back.
Style.SHELL_STYLES = { daylight = { label = "Daylight" } }
Style.SHELL_STYLE_ORDER = { "daylight" }
Style.SHELL_PIECES = { "border", "band", "shadow", "background", "bevel" }

-- The textures of one of a shell's piece groups.
local function piecesOf(s, group, out)
    local function add(t) if t then out[#out + 1] = t end end
    local function all(list) for _, t in pairs(list or {}) do add(t) end end
    if group == "border" then
        all(s.border); all(s.fillet); all(s.slantFill); all(s.lineSlant)
        if s.cutEdge then add(s.cutEdge.outline) end
        all(Style.EdgePieces(s.border.TOP)); all(Style.EdgePieces(s.border.BOTTOM))
    elseif group == "band" then
        all(s.band); all(s.bandCap); all(s.bandSlant); add(s.lit)
        if s.cutEdge then add(s.cutEdge.band) end
        all(Style.EdgePieces(s.band.TOP)); all(Style.EdgePieces(s.band.BOTTOM))
    elseif group == "shadow" then
        all(s.shadow)
        -- The border glow lies where the shadow does and goes with it.
        if s.glow and DUI.ShellGlow then DUI.ShellGlow.Pieces(s, out) end
    elseif group == "background" then
        add(s.bg)
        all(s.holeParts)
    elseif group == "bevel" then
        add(s.bevelTop); add(s.bevelBottom)
    end
    return out
end

-- Adds or updates a style. spec: label, desc, hide (piece groups), layout(layer, look), lean, owner.
function Style.AddShellStyle(key, spec)
    if not Style.SHELL_STYLES[key] then Style.SHELL_STYLE_ORDER[#Style.SHELL_STYLE_ORDER + 1] = key end
    local hide = {}
    for _, group in ipairs(spec.hide or {}) do hide[#hide + 1] = group end
    Style.SHELL_STYLES[key] = { label = spec.label, desc = spec.desc, hide = hide, layout = spec.layout,
                                lean = spec.lean == true, owner = spec.owner }
    if general().shellStyle == key and DUI.NotifyStyleChanged then DUI.NotifyStyleChanged() end
end

-- The style to draw with now, or nil for Daylight's own. One that's gone (its
-- addon off) or broke draws Daylight's; the saved pick is kept.
function Style.PickedShellStyle()
    local key = general().shellStyle
    local st = key and key ~= "daylight" and Style.SHELL_STYLES[key]
    if st and not st.broken then return key, st end
    return nil
end

-- What a style's layout is told: sizes in screen pixels, the player's colors,
-- one table per shell refilled each time.
local function shellStyleLook(s, g, T, R, S, w, h)
    local look = s.styleLook or {}
    s.styleLook = look
    local rb, rd, sc = Style.RestColors(s)
    local bc, dc = s.opts.borderColor or rb, s.opts.bandColor or rd
    local ba = shellAlpha(s, g)
    local bgc, bgA = backOf(s)
    local sa = s.opts.shadowAlpha or g.shadowAlpha
    sc = s.opts.shadowColor or sc
    look.borderPx, look.cornerPx, look.shadowPx = T, R, S
    look.border = { bc[1], bc[2], bc[3], ba }
    look.band = { dc[1], dc[2], dc[3], ba }
    look.shadow = { sc[1], sc[2], sc[3], sa }
    look.background = { bgc[1], bgc[2], bgc[3], bgA }
    look.heavy, look.window, look.lean = Style.IsHeavy(s), s.opts.window ~= nil and s.opts.window ~= false, s.lean
    look.w, look.h, look.frame = w, h, s:GetParent()
    return look
end

-- Run at the end of every layout: hide what the style takes over, then its layout.
local function applyShellStyle(s, g, T, R, S, w, h)
    local key, st = Style.PickedShellStyle()
    -- opts.shellStyle: this shell shows that style whatever is picked (a theme's sample card).
    local own = s.opts.shellStyle
    if own then
        st = own ~= "daylight" and Style.SHELL_STYLES[own] or nil
        if st and st.broken then st = nil end
        key = own
    end
    if st and s.lean and not st.lean then st = nil end
    if not st then
        if s.styleLayer then s.styleLayer:Hide() end
        return
    end
    local hid = {}
    local list = {}
    for _, group in ipairs(st.hide) do piecesOf(s, group, list) end
    for _, t in ipairs(list) do
        if t:IsShown() then
            t:Hide()
            hid[#hid + 1] = t
        end
    end
    s.styleHid = hid
    local layer = s.styleLayer
    if not layer then
        layer = CreateFrame("Frame", nil, s)
        layer:SetAllPoints(s)
        layer:EnableMouse(false)
        s.styleLayer = layer
    end
    layer:Show()
    local ok = DUI.SafeCallAs(st.owner or key, st.layout, layer, shellStyleLook(s, g, T, R, S, w, h))
    if not ok and not st.broken then
        -- Drawn as Daylight from now on, everywhere at once.
        st.broken = true
        if DUI.Print then DUI.Print(string.format(DUI.L["%s: its shell style stopped working, so Daylight UI's own is drawn."], st.owner or key)) end
        if DUI.NotifyStyleChanged then DUI.NotifyStyleChanged() end
    end
end

-- Where a soft ring sits around a shell: the shadow's own shape.
-- set: 8 textures keyed like s.shadow; S: its reach in the shell's units; geo:
-- the shell's measures from its last layout (s.geo); art: { square = file,
-- round = fn(curve, reach) }. Places and shows or hides the pieces; their
-- colors are the caller's. The shadow and every glow ring use this one, so an
-- angled end, a seam or a joined top is handled the same for all.
-- art.hollow: a round corner's art is solid from the curve's center out to the
-- outline, which lies under the frame. A light showed there through a
-- see-through background or border as a colored square in each corner, so it
-- is cleared to a pixel inside the outline's outer edge.
function Style.PlaceSoftRing(s, set, S, geo, art)
    local T, R, angled, under, cut, sl = geo.T, geo.R, geo.angled, geo.under, geo.cut, geo.sl
    local joined, H, refH, seamT, seamB = geo.joined, geo.H, geo.refH, geo.seamT, geo.seamB
    -- The shadow follows the outline. With a curve wider than the border, its
    -- corners center on the curve's center and its edges start where the curve
    -- ends, so no square shadow shows outside a round corner.
    local round = R > T
    local E = round and R or T
    -- A sharp (angled) end's corners cast a square corner's shadow.
    local EL, ER = angled.left and T or E, angled.right and T or E
    -- A set of files by core size (the glow's halo) picks the square corner's too.
    local square = art.square
    if type(square) == "function" then square = square(T, S) end
    for _, key in ipairs(CORNER_KEYS) do
        local o = SHADOW_ANCHOR[key]
        local c = set[key]
        local own = round and not sharpAt(angled, key)
        local Ek = own and E or T
        -- Clamped: when wrapped, the far tip blends with the solid core across the
        -- texture's edge and leaves a dark dot off each corner.
        c:SetTexture(own and art.round(E, S) or square, "CLAMP", "CLAMP")
        c:SetTexCoord(unpack(CORNER_COORDS[key]))
        c:ClearAllPoints()
        c:SetSize(Ek + S, Ek + S)
        c:SetPoint(o[1], s, key, o[2] * Ek, o[3] * Ek)
        if art.hollow then hole(s, c, key, E, own and (E - DUI.Pixel.Px(s, 1)) or 0) end
    end
    set.TOP:ClearAllPoints()
    set.TOP:SetPoint("BOTTOMLEFT", s, "TOPLEFT", EL, 0)
    set.TOP:SetPoint("TOPRIGHT", s, "TOPRIGHT", -ER, S)
    set.BOTTOM:ClearAllPoints()
    set.BOTTOM:SetPoint("TOPLEFT", s, "BOTTOMLEFT", E, 0)
    set.BOTTOM:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -E, -S)
    set.LEFT:ClearAllPoints()
    set.LEFT:SetPoint("TOPRIGHT", s, "TOPLEFT", 0, -E)
    set.LEFT:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", -S, E)
    set.RIGHT:ClearAllPoints()
    set.RIGHT:SetPoint("TOPLEFT", s, "TOPRIGHT", 0, -E)
    set.RIGHT:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", S, E)

    -- An angled end has no square shadow. The bottom shadow stops at the cut (the
    -- top one does at an end leaning under, where the bottom corner sticks out).
    for _, key in ipairs(CORNER_KEYS) do
        local end_ = END_OF[key]
        local out = leans(under, end_) and "BOTTOM" or "TOP"
        set[key]:SetShown(not angled[end_] or key:find(out) ~= nil)
    end
    set.LEFT:Show()
    set.RIGHT:Show()
    -- A frame continuing another's angle is joined to it along its top, so it
    -- casts no shadow there (a square corner would poke past the line).
    set.TOP:SetShown(not joined)
    if joined then
        set.TOPLEFT:Hide()
        set.TOPRIGHT:Hide()
    end
    -- A side overlapped by another frame (see Style.Seams) casts no shadow, since
    -- the neighbor may draw under it and the shadow would lie over its border.
    -- (The bottom edge isn't shown anywhere else, so it's reset here.)
    set.BOTTOM:Show()
    for _, k in ipairs(SEAM_PIECES) do
        if s.seam and s.seam[k[1]] then
            set[k[1]]:Hide()
            set[k[2]]:Hide()
            set[k[3]]:Hide()
        end
    end
    -- With no corner shadow at a seam, the side shadows run on to it so the
    -- stack's sides read as one unbroken shadow. Neighbors share the border line
    -- there, and the frame below leaves it to the one above so no strip is
    -- shadowed twice.
    -- An angled side's shadow leans with the cut: a strip outside where the line
    -- meets the bottom, its top corners sheared out to where the line crosses the
    -- strip's top (partway down the line for a joined frame).
    for _, side in ipairs(ENDS) do
        -- How far in the line already is at this frame's top. A dropped end's
        -- line (ref.drop) starts lower, at the same slope.
        local cutTop = cut * math.max(0, refH - dropOf(sl and sl.ref, side) - H) / refH
        local t = side == "left" and set.LEFT or set.RIGHT
        -- Below the shared border line or the square top corner's shadow.
        local top = (seamT or joined or angled[side]) and -T or -E
        -- Above the bottom corner's shadow; at an angle that's a square one moved in
        -- to where the cut meets the bottom.
        local bottom = seamB and 0 or (angled[side] and T or E)
        local inX, lean = 0, 0
        if angled[side] then
            -- Where the line crosses the strip's bottom and top, measured in from the
            -- end. lean is how far its top sits out past its bottom.
            local yb, yt = H - bottom, -top
            if leans(under, side) then
                inX = cut * (refH - yb) / refH
                lean = cut * (yt - yb) / refH
            else
                inX = cutTop + cut * yb / refH
                lean = cut * (yb - yt) / refH
            end
            -- The corner the cut runs into: a square one's shadow, moved in.
            local key = (leans(under, side) and TOP_AT or BOTTOM_AT)[side]
            if leans(under, side) or not seamB then
                local c, o = set[key], SHADOW_ANCHOR[key]
                c:SetTexture(square)
                c:ClearAllPoints()
                c:SetSize(T + S, T + S)
                c:SetPoint(o[1], s, key, o[2] * (T + cut), o[3] * T)
                c:SetShown(not leans(under, side) or not (joined or seamT))
            end
        end
        t:ClearAllPoints()
        if side == "left" then
            t:SetPoint("TOPRIGHT", s, "TOPLEFT", inX, top)
            t:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", inX - S, bottom)
        else
            t:SetPoint("TOPLEFT", s, "TOPRIGHT", -inX, top)
            t:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", S - inX, bottom)
        end
        if t.SetVertexOffset then
            -- Vertex 1 is upper left, 3 upper right: shear the top out along the cut.
            if side == "left" then lean = -lean end
            DUI.SafeCall(t.SetVertexOffset, t, 1, lean, 0)
            DUI.SafeCall(t.SetVertexOffset, t, 3, lean, 0)
        end
    end
    if angled.left or angled.right then
        -- Along the bottom (or the top, at an end leaning under) the shadow starts
        -- where the cut meets that edge.
        set.BOTTOM:ClearAllPoints()
        set.BOTTOM:SetPoint("TOPLEFT", s, "BOTTOMLEFT", shadowFrom(angled, under, "left", "BOTTOM", E, cut, T), 0)
        set.BOTTOM:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -shadowFrom(angled, under, "right", "BOTTOM", E, cut, T), -S)
        if under then
            set.TOP:ClearAllPoints()
            set.TOP:SetPoint("BOTTOMLEFT", s, "TOPLEFT", shadowFrom(angled, under, "left", "TOP", E, cut, T), 0)
            set.TOP:SetPoint("TOPRIGHT", s, "TOPRIGHT", -shadowFrom(angled, under, "right", "TOP", E, cut, T), S)
        end
    end
    -- No shadow: hidden, not sized to 0 (a zero size draws the texture at its own
    -- size, leaving big pale squares around a frame with no border).
    if S <= 0 then
        for _, tex in pairs(set) do tex:Hide() end
    end
end

local SHADOW_ART = { square = SHADOW, round = shadowRound }

-- The shadow's color and strength on its pieces.
local function paintShadowColors(s, g)
    local sh = s.shadow
    local a = s.opts.shadowAlpha or g.shadowAlpha
    local sc = s.opts.shadowColor or select(3, Style.RestColors(s))
    for _, key in ipairs(CORNER_KEYS) do sh[key]:SetVertexColor(sc[1], sc[2], sc[3], a) end
    local full, none = Style.ShadowColors(sc, a)
    -- VERTICAL puts the first color at the bottom, HORIZONTAL at the left.
    sh.TOP:SetGradient("VERTICAL", full, none)
    sh.BOTTOM:SetGradient("VERTICAL", none, full)
    sh.LEFT:SetGradient("HORIZONTAL", none, full)
    sh.RIGHT:SetGradient("HORIZONTAL", full, none)
end

-- A thick border's own corner cap. The dark cap rounds the contents' corner
-- off in the outline's color, which is right for a plain border but left a
-- thick one's inner line swelling into a wedge at each corner. This one lies
-- over it in the band's color, a pixel outside the inner curve, so the line
-- stays one pixel wide all the way round. Made the first time a shell needs it.
local function bandCapFor(s, key)
    local cap = s.bandCap[key]
    if cap then return cap end
    cap = cornerTexture(s.over, "OVERLAY", 7, FILLET, key)
    s.bandCap[key] = cap
    -- A frame already angled or cut gave its pieces their masks before this one.
    local frame = s:GetParent()
    local sl = Style.GetSlant(frame)
    if sl and sl.shelled then
        Style.Clip(frame, cap, "outer")
        Style.Near(frame, cap, END_OF[key])
    end
    if s.cutEdge and key == "BOTTOMRIGHT" then Style.CutCorner(frame, Style.GetCut(frame), cap) end
    return cap
end

-- A frame's size as plain numbers, or nil when it can't be read or is secret.
-- (pcall because a shell on a client-owned aura button may not be able to read
-- its size. A frame sized from an aura container reads back a secret number,
-- which is still type "number" but can't be compared.)
local function plainSize(f)
    local okW, w = pcall(f.GetWidth, f)
    local okH, h = pcall(f.GetHeight, f)
    if not (okW and okH) or type(w) ~= "number" or type(h) ~= "number" or isSecret(w) or isSecret(h) then return nil end
    return w, h
end

-- A shell's border (T), its outer corner curve (R) and the inner curve that
-- rounds off its contents (F), from its settings and its size now.
local function shellCurve(s, g)
    local T = DUI.Pixel.Px(s, shellBorderPx(s))
    -- The corner curve is its own size, so a thick border can stay nearly
    -- square and a thin one can still be very round.
    local R = DUI.Pixel.Px(s, s.opts.cornerPx or g.cornerPx)
    local w, h = plainSize(s)
    local sized = w and h and w > 0 and h > 0
    -- Never rounder than half the frame's smaller side, or the shape breaks.
    if sized then R = math.min(R, math.min(w, h) / 2) end
    -- Past about 3.4x the border thickness the corner caps would poke outside
    -- the curve, so the curve stops growing there.
    if T > 0 then R = math.min(R, T * 3.4) end
    local F = math.max(0, R - T)
    -- The inner curve rounds off the contents' corners. With a thick border
    -- and a big rounding it grew past a thin bar's height and ate its ends, so
    -- it stays within a quarter of the inside's smaller side. Its center
    -- then sits nearer the corner than the outline's.
    if sized then F = math.min(F, math.max(0, math.min(w, h) - 2 * T) / 4) end
    -- Keep the outline's outer curve on the same center as the inner one. When
    -- the inner curve was held back above, an outer curve left at full size
    -- thinned the outline at each corner, which on small pieces like combo
    -- pips looked like broken corners.
    if R > T then R = math.min(R, T + F) end
    return T, R, F
end

local noteShellLaid -- set with the slant's own records below

function Style.LayoutShell(s)
    layoutCount = layoutCount + 1
    s.dirty = false
    -- What a shell style hid last time shows again: this layout decides anew.
    local hid = s.styleHid
    if hid then
        s.styleHid = nil
        for _, t in ipairs(hid) do t:Show() end
    end
    -- Laid out from whatever is current now, so the last Style.Slant's record of
    -- what it laid out from no longer stands (noted again at the end).
    local was = Style.GetSlant(s:GetParent())
    if was then was.laid = false end
    if s.cutEdge then layoutCutEdge(s, Style.GetCut(s:GetParent())) end
    local g = shellLook(s)
    local T, R, F = shellCurve(s, g)
    -- A ring drawn just outside another shell (opts.around) curves around that
    -- shell's own corner, a border wider, so the two stay evenly apart.
    local inner = s.opts.around and s.opts.around()
    if inner then
        local _, Ri = shellCurve(inner, shellLook(inner))
        F = Ri
        R = Ri > 0 and Ri + T or 0
    end
    local C = T + F
    -- The Classic theme's art for this border. Its corner pieces hold the whole turn
    -- of the metal (gk, their size), so the straight edges start where they end.
    local heavy = Style.IsHeavy(s)
    local unit = DUI.Pixel.Px(s, 1)
    local gilt, gk
    if DUI.Gilt then gilt, gk = DUI.Gilt.Fit(s, math.floor(T / unit + 0.5), math.floor(R / unit + 0.5), heavy) end
    gk = gk and gk * unit
    s.radius = R -- the angled end's masks stay clear of the curve (LayoutSlant)
    -- A shell's own shadow size, color and strength (a glow is a colored shadow),
    -- or the general ones.
    local S = DUI.Pixel.Px(s, s.opts.shadowPx or g.shadowPx)
    local one = DUI.Pixel.Px(s, 1)
    local b, sh = s.border, s.shadow
    -- (The outline's and band's colors are set by Style.PaintShellColors at the end.)
    local ba = shellAlpha(s, g)

    -- An angled end is its own corner: sharp, with the cut as the edge. Only
    -- square ends are rounded, since a curve and a straight cut never line up and
    -- a rounded corner under the angle mask left steps and slivers.
    local sl = Style.GetSlant(s:GetParent())
    local cut = (sl and sl.side) and sl.cut or 0
    -- Kept on the shell instead of recreated: a plate in a crowd is laid out
    -- often, and every table created here was garbage for the game to collect.
    local angled = s.angled or {}
    s.angled = angled
    angled.left = sl and (sl.side == "left" or sl.side == "both") or false
    angled.right = sl and (sl.side == "right" or sl.side == "both") or false
    -- How far each end's top and bottom edges stop short of the corner, and how
    -- far its side edge starts below the top. At a sharp end the top and bottom
    -- run to the edge and cover the corner square themselves.
    local RL, RR = angled.left and 0 or R, angled.right and 0 or R
    local VL, VR = angled.left and T or R, angled.right and T or R
    local lineArt = gilt == "line"
    local RK = lineArt and gk or R
    if lineArt then
        if not angled.left then RL, VL = gk, gk end
        if not angled.right then RR, VR = gk, gk end
    end

    if b.TOP then
    for _, key in ipairs(CORNER_KEYS) do
        local c = b[key]
        c:ClearAllPoints()
        c:SetSize(RK, RK)
        c:SetPoint(key, s, key, 0, 0)
        -- A zero size would draw the texture at its own size; hide instead.
        c:SetShown(RK > 0 and not sharpAt(angled, key))
        -- Only the ring of border shows; inside the curve (radius F) is the
        -- frame's own contents.
        hole(s, c, key, C, lineArt and 0 or F)
    end
    -- Edges run between the corner curves and are the full border thickness,
    -- so together they also fill the square part of each corner.
    b.TOP:ClearAllPoints()
    b.TOP:SetPoint("TOPLEFT", s, "TOPLEFT", RL, 0)
    b.TOP:SetPoint("BOTTOMRIGHT", s, "TOPRIGHT", -RR, -T)
    b.BOTTOM:ClearAllPoints()
    b.BOTTOM:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", RL, 0)
    b.BOTTOM:SetPoint("TOPRIGHT", s, "BOTTOMRIGHT", -RR, T)
    b.LEFT:ClearAllPoints()
    b.LEFT:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -VL)
    b.LEFT:SetPoint("BOTTOMRIGHT", s, "BOTTOMLEFT", T, VL)
    b.RIGHT:ClearAllPoints()
    b.RIGHT:SetPoint("TOPRIGHT", s, "TOPRIGHT", 0, -VR)
    b.RIGHT:SetPoint("BOTTOMLEFT", s, "BOTTOMRIGHT", -T, VR)
    -- At an angled end the side edge lies entirely outside the contents' line,
    -- under the cut's own strips (slantFill, the band and its line) in the same
    -- colors, so drawing it would only cost a masked texture.
    b.LEFT:SetShown(not angled.left)
    b.RIGHT:SetShown(not angled.right)
    for key, sign in pairs(FILLET_SIGN) do
        local f = s.fillet[key]
        f:ClearAllPoints()
        f:SetSize(F, F)
        f:SetPoint(key, s, key, sign[1] * T, sign[2] * T)
        -- opts.coveredEnd: that end sits under something round on a higher frame (a
        -- unit frame's portrait ring), where caps drew over it.
        f:SetShown(F > 0 and not sharpAt(angled, key) and END_OF[key] ~= s.opts.coveredEnd
            and not (s.join and s.join.gilt and END_OF[key] == s.join.side))
    end
    end

    -- Heavy band: one pixel inside the outline, one pixel short of the
    -- contents, so black lines frame it on both sides.
    local eL, eR
    if not s.lean then
    local Tb = math.max(0, T - 2 * one)
    local Rb = math.max(0, R - one)
    local rimArt = gilt == "rim"
    if rimArt then Rb = gk end
    local band, lit, dark = s.band, Style.BAND_LIT, Style.BAND
    for key, sign in pairs(FILLET_SIGN) do
        local c = band[key]
        c:ClearAllPoints()
        c:SetSize(Rb, Rb)
        c:SetPoint(key, s, key, sign[1] * one, sign[2] * one)
        c:SetShown(heavy and Rb > 0 and not sharpAt(angled, key))
        -- The band's ring stops a pixel short of the contents (its inner
        -- black line is the outline's ring).
        hole(s, c, key, C, F > 0 and not rimArt and (F + one) or 0)
        local capOn = heavy and F > 0 and s.over ~= nil and not sharpAt(angled, key)
            and END_OF[key] ~= s.opts.coveredEnd
        local cap = capOn and bandCapFor(s, key) or s.bandCap[key]
        if cap then
            if capOn then
                cap:ClearAllPoints()
                cap:SetSize(F + one, F + one)
                cap:SetPoint(key, s, key, sign[1] * (T - one), sign[2] * (T - one))
            end
            cap:SetShown(capOn)
        end
    end
    local e = one + Rb
    -- Like the outline: at a sharp end the band's top and bottom run out to the
    -- edge (the angle mask trims them) and its side starts below them.
    eL, eR = angled.left and one or e, angled.right and one or e
    local vL, vR = angled.left and (one + Tb) or e, angled.right and (one + Tb) or e
    band.TOP:ClearAllPoints()
    band.TOP:SetPoint("TOPLEFT", s, "TOPLEFT", eL, -one)
    band.TOP:SetPoint("BOTTOMRIGHT", s, "TOPRIGHT", -eR, -(one + Tb))
    band.BOTTOM:ClearAllPoints()
    band.BOTTOM:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", eL, one)
    band.BOTTOM:SetPoint("TOPRIGHT", s, "BOTTOMRIGHT", -eR, one + Tb)
    band.LEFT:ClearAllPoints()
    band.LEFT:SetPoint("TOPLEFT", s, "TOPLEFT", one, -vL)
    band.LEFT:SetPoint("BOTTOMRIGHT", s, "BOTTOMLEFT", one + Tb, vL)
    band.RIGHT:ClearAllPoints()
    band.RIGHT:SetPoint("TOPRIGHT", s, "TOPRIGHT", -one, -vR)
    band.RIGHT:SetPoint("BOTTOMLEFT", s, "BOTTOMRIGHT", -(one + Tb), vR)
    for _, key in ipairs(EDGE_KEYS) do
        -- (Its side edge at an angled end is covered, like the outline's.)
        band[key]:SetShown(heavy and not angled[END_OF[key] or ""])
    end
    s.lit:ClearAllPoints()
    s.lit:SetPoint("TOPLEFT", s, "TOPLEFT", eL, -one)
    s.lit:SetPoint("TOPRIGHT", s, "TOPRIGHT", -eR, -one)
    s.lit:SetHeight(one)
    -- How much lighter the lit line is than the plain band, added to any band.
    s.lit:SetVertexColor(lit[1] - dark[1], lit[2] - dark[2], lit[3] - dark[3], ba)

    s.bg:ClearAllPoints()
    s.bg:SetPoint("TOPLEFT", s, "TOPLEFT", T, -T)
    s.bg:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -T, T)
    Style.PaintBack(s)
    s.bg:SetShown(not s.opts.noBackground)
    Style.LayoutHole(s, T)

    s.bevelTop:ClearAllPoints()
    s.bevelTop:SetPoint("TOPLEFT", s, "TOPLEFT", T, -T)
    s.bevelTop:SetPoint("TOPRIGHT", s, "TOPRIGHT", -T, -T)
    s.bevelTop:SetHeight(one)
    s.bevelTop:SetColorTexture(1, 1, 1, 0.06)
    s.bevelBottom:ClearAllPoints()
    s.bevelBottom:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", T, T)
    s.bevelBottom:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -T, T)
    s.bevelBottom:SetHeight(one)
    s.bevelBottom:SetColorTexture(0, 0, 0, 0.35)
    s.bevelTop:SetShown(not s.opts.noBevel)
    s.bevelBottom:SetShown(not s.opts.noBevel)
    end

    -- The shadow's place, shared with every soft ring laid around the shell
    -- (the border glow): one table kept on the shell, refilled here.
    local under = sl and sl.under
    local joined = sl and sl.ref ~= nil
    local H = 1
    if angled.left or angled.right then
        local owner = s:GetParent()
        local okH2, hh = pcall(owner.GetHeight, owner)
        if okH2 and type(hh) == "number" and not isSecret(hh) and hh > 0 then H = hh end
    end
    local geo = s.geo or {}
    s.geo = geo
    geo.T, geo.R, geo.angled, geo.under, geo.cut, geo.sl, geo.joined = T, R, angled, under, cut, sl, joined
    geo.H, geo.refH = H, (sl and sl.ref and sl.ref.height) or H
    geo.seamT, geo.seamB = s.seam and s.seam.TOP, s.seam and s.seam.BOTTOM
    Style.PlaceSoftRing(s, sh, S, geo, SHADOW_ART)
    paintShadowColors(s, g)
    -- The border glow, in the shadow's place (ShellGlow.lua).
    local Glow = DUI.ShellGlow
    if Glow then Glow.Layout(s, geo) end
    local sw, shh = plainSize(s)
    if s.lean then
        Style.PaintShellColors(s)
        applyShellStyle(s, g, T, R, S, sw, shh)
        return
    end
    for _, side in ipairs(ENDS) do
        local fill = s.slantFill[side]
        local top, bottom = TOP_AT[side], BOTTOM_AT[side]
        if angled[side] then
            fill:ClearAllPoints()
            fill:SetPoint(top, s, top, 0, 0)
            fill:SetPoint(bottom, s, bottom, 0, 0)
            fill:SetWidth(cut + 3 * T)
        end
        -- (opts.noCutFill: a border-only ring draws its angled end itself. This
        -- fill's inner trim is normally hidden under a frame's contents, and with no
        -- contents it shows as a wedge.)
        fill:SetShown(angled[side] and not s.opts.noCutFill)
        -- The band and its inner line along the cut: fills clipped to lines one pixel
        -- and one border-minus-a-pixel inside the edge, kept off the top and bottom
        -- borders so those keep their own layers.
        local bandFill, lineFill = s.bandSlant[side], s.lineSlant[side]
        local on = heavy and angled[side]
        if on then
            bandFill:ClearAllPoints()
            bandFill:SetPoint(top, s, top, 0, -one)
            bandFill:SetPoint(bottom, s, bottom, 0, one)
            bandFill:SetWidth(cut + 3 * T)
            lineFill:ClearAllPoints()
            lineFill:SetPoint(top, s, top, 0, -(T - one))
            lineFill:SetPoint(bottom, s, bottom, 0, T - one)
            lineFill:SetWidth(cut + 3 * T)
        end
        bandFill:SetShown(on)
        lineFill:SetShown(on)
    end
    -- The lit line ends where the band's own line crosses its lower edge (one
    -- pixel in, two down), so it needs no mask and sits a pixel short of the cut
    -- at its top.
    if heavy and not joined and (angled.left or angled.right) then
        local slope = math.sqrt(H * H + cut * cut) / H
        local inset = one * slope + cut * 2 * one / H
        -- At an end leaning under, the line is furthest in at the lit line's top.
        local insetUnder = one * slope + cut * (H - one) / H
        s.lit:ClearAllPoints()
        s.lit:SetPoint("TOPLEFT", s, "TOPLEFT", litFrom(angled, under, "left", eL, inset, insetUnder), -one)
        s.lit:SetPoint("TOPRIGHT", s, "TOPRIGHT", -litFrom(angled, under, "right", eR, inset, insetUnder), -one)
        s.lit:SetHeight(one)
    end
    -- opts.noLit: no lit top line (a frame with a portrait set into it: the
    -- line would end at the portrait on top and the bottom has none).
    s.litShown = heavy and not joined and not s.opts.noLit and gilt ~= "rim"
    s.lit:SetShown(s.litShown)
    Style.PaintShellColors(s)
    Style.LayoutSlant(s:GetParent())
    applyShellStyle(s, g, T, R, S, sw, shh)
    noteShellLaid(s, sl)
end

-- Marks a frame's top and/or bottom as overlapped by a neighbor in a stack
-- (borders sharing a line), so no shadow is cast there.
function Style.Seams(frame, top, bottom)
    local s = shellOf[frame]
    if not s then return end
    top, bottom = top == true, bottom == true
    if s.seam and s.seam.TOP == top and s.seam.BOTTOM == bottom then return end
    s.seam = { TOP = top, BOTTOM = bottom }
    Style.LayoutShell(s)
end

-- Slant: an angled end on a frame. Textures registered with Style.Clip get a
-- mask whose slanted quarter sits over the cut, with the mask's solid edge
-- clamped across the rest so everything else stays visible. "outer" clips
-- follow the frame's edge and "inner" ones sit a border's width inside it, so
-- a soft band of border color runs along the cut. "band" and "line" place the
-- heavy border's layers between the two.

local slantOf = setmetatable({}, { __mode = "k" })

-- Whether a clip masks this end: the end is angled, the clip belongs to it,
-- and on a wide frame a piece near the other end skips it.
local function cutsAt(clip, side, roomy, end_)
    return (side == end_ or side == "both") and (not clip.only or clip.only == end_)
        and not (roomy and clip.near and clip.near ~= end_)
end
local masksOf = setmetatable({}, { __mode = "k" }) -- owner frame -> { outer = mask, inner = mask }
local clipOf = setmetatable({}, { __mode = "k" }) -- texture -> { frame, clip }, its last Style.Clip

function Style.GetSlant(frame) return slantOf[frame] end

-- What a slant's last layout was made from, so asking again for the same shape
-- can skip it. A full shell layout (a repaint, the shell made again, a seam)
-- notes the same record from what it used, and a clip added or moved clears
-- sl.laid, so only the inputs below are left to compare. Every setting change
-- and repaint moves lookGen: a look changed in a fight waits for the repaint
-- after it, and a slant asked for meanwhile must still pick it up the way it
-- always did.
local lookGen = 0
local function lookMoved() lookGen = lookGen + 1 end
DUI.On("SettingChanged", lookMoved)
DUI.On("RepaintCore", lookMoved)

local SLANT_KEYS = { "side", "cut", "under", "hasRef", "refFrame", "refH", "drop", "dropL", "dropR", "fw", "fh",
    "fu", "sw", "sh", "su", "border", "heavy", "corner", "shadow", "shadowA", "look", "gen", "edgeCut", "seam" }
local slantNow = {}

-- Fills t with the slant's inputs now. False when one can't be read (a secret
-- size), so nothing is skipped then.
local function slantInputs(t, frame, s, side, cut, ref, under)
    t.side, t.cut, t.under = side, cut, under
    t.hasRef = ref ~= nil
    t.refFrame, t.refH, t.drop, t.dropL, t.dropR = nil, nil, nil, nil, nil
    if ref then
        local d = ref.drop
        t.refFrame, t.refH = ref.frame, ref.height
        if type(d) == "table" then t.dropL, t.dropR = d.left, d.right else t.drop = d end
    end
    local fw, fh = plainSize(frame)
    if not fw then return false end
    t.fw, t.fh, t.fu = fw, fh, DUI.Pixel.Unit(frame)
    local look = shellLook(s)
    t.look, t.gen, t.border = look, lookGen, shellBorderPx(s)
    t.sw, t.sh, t.su, t.heavy, t.corner, t.shadow, t.shadowA, t.edgeCut, t.seam = nil, nil, nil, nil, nil, nil, nil, nil, nil
    if s then
        local sw, sh = plainSize(s)
        if not sw then return false end
        local o = s.opts
        t.sw, t.sh, t.su = sw, sh, DUI.Pixel.Unit(s)
        t.heavy = Style.IsHeavy(s)
        t.corner, t.shadow, t.shadowA = o.cornerPx or look.cornerPx, o.shadowPx or look.shadowPx, o.shadowAlpha or look.shadowAlpha
        t.edgeCut, t.seam = s.cutEdge and Style.GetCut(frame) or nil, s.seam
    end
    return true
end

-- The shell's own options are compared one by one: a caller may change one in
-- place before asking for the slant again.
local function sameOpts(sl, opts)
    local snap, n = sl.optsSnap, 0
    for k, v in pairs(opts) do
        if snap[k] ~= v then return false end
        n = n + 1
    end
    return n == sl.optsN
end

local function slantSame(sl, frame, s, side, cut, ref, under)
    local was = sl.key
    -- A shell marked for its next show was skipped by a repaint while hidden.
    if s and s.dirty then return false end
    if not (was and slantInputs(slantNow, frame, s, side, cut, ref, under)) then return false end
    for _, k in ipairs(SLANT_KEYS) do
        if slantNow[k] ~= was[k] then return false end
    end
    if s then return sameOpts(sl, s.opts) end
    return true
end

-- Records what this layout was made from. Returns whether it could.
local function slantNote(sl, frame, s, side, cut, ref, under)
    local key = sl.key or {}
    sl.key = key
    if not slantInputs(key, frame, s, side, cut, ref, under) then return false end
    if s then
        local snap = sl.optsSnap or {}
        sl.optsSnap = snap
        for k in pairs(snap) do snap[k] = nil end
        local n = 0
        for k, v in pairs(s.opts) do
            snap[k] = v
            n = n + 1
        end
        sl.optsN = n
    end
    return true
end

-- After a full layout: what the shell's own pieces were laid from, and the
-- slant's record too, so the Style.Slant that nearly always follows a
-- Style.Shell (or a repaint) finds its shape already drawn. The shell's record
-- holds the cut only at an angled end: a straight shell ignores it.
noteShellLaid = function(s, sl)
    local frame = s:GetParent()
    local rec = s.laidFrom or {}
    s.laidFrom = rec
    local side = sl and sl.side
    rec.ok = slantNote(rec, frame, s, side, side and sl.cut, sl and sl.ref, sl and sl.under)
    if sl and sl.shelled then sl.laid = slantNote(sl, frame, s, sl.side, sl.cut, sl.ref, sl.under) end
end

-- Whether the shell's own pieces already stand as a full layout would lay them
-- for this shape: then only the slant's masks need laying (a clip added, a new
-- shell's first straight Style.Slant).
local function shellStands(s, frame, side, cut, ref, under)
    local rec = s.laidFrom
    return rec ~= nil and rec.ok == true and slantSame(rec, frame, s, side, side and cut, ref, under)
end

-- side is "left", "right", "both" or nil (no slant). cut is the width of each
-- angled part in the frame's own units. ref (optional) continues another
-- frame's angle: { frame = f, height = h } measures the cut from f's top
-- corner over a total height h, so both frames share one line.
-- under (optional): "left" or "right", an angled end whose bottom corner
-- sticks out instead of its top. With side "both" that end's cut runs
-- parallel to the other one (a slanted box, not a trapezoid). under "both"
-- (side "both" only) leans both ends, giving a trapezoid wider at the bottom
-- (the player's cast bar between the frames). Not combined with ref.
function Style.Slant(frame, side, cut, ref, under)
    local sl = slantOf[frame]
    if not sl then
        sl = { clips = {} }
        slantOf[frame] = sl
    end
    -- A piece clipped (Style.Clip) before the first slant leaves the table made
    -- already; the shell still needs its own clips then, or its ends stay square.
    if not sl.shelled then
        local s = shellOf[frame]
        sl.shelled = s ~= nil
        if s then
            -- Pieces at one end (a side edge, its corners) never reach the other end's
            -- cut, so they skip its mask. A masked texture is the slow kind of drawing
            -- (see LayoutSlant's `near`).
            for _, key in ipairs(BORDER_KEYS) do
                Style.Clip(frame, s.border[key], "outer")
                Style.Near(frame, s.border[key], END_OF[key])
            end
            -- The angled end's layers are strips between two lines, so none lies under
            -- the contents. A faded frame fades each piece separately, and an overlap
            -- would show through the bars.
            local toNext = function() return Style.IsHeavy(s) and "band" or "inner" end
            Style.Clip(frame, s.slantFill.left, "outer", toNext, "left")
            Style.Clip(frame, s.slantFill.right, "outer", toNext, "right")
            Style.Clip(frame, s.bg, "inner")
            Style.Clip(frame, s.bevelTop, "inner")
            Style.Clip(frame, s.bevelBottom, "inner")
            for _, key in ipairs(CORNER_KEYS) do
                Style.Clip(frame, s.fillet[key], "outer")
                Style.Near(frame, s.fillet[key], END_OF[key])
            end
            for key, cap in pairs(s.bandCap) do
                Style.Clip(frame, cap, "outer")
                Style.Near(frame, cap, END_OF[key])
            end
            for key, tex in pairs(s.band) do
                Style.Clip(frame, tex, "band")
                Style.Near(frame, tex, END_OF[key])
            end
            -- (The lit line stops short of the cut itself; see LayoutShell.)
            for _, side in ipairs(ENDS) do
                Style.Clip(frame, s.bandSlant[side], "band", "line", side)
                Style.Clip(frame, s.lineSlant[side], "line", "inner", side)
            end
        end
    end
    -- No cut means a straight end. An end marked angled loses its side edge and
    -- gets a zero-width mask, which cut the combo pips' outline and background.
    if not cut or cut <= 0 then side = nil end
    under = (not ref and under and (side == under or side == "both") and (under ~= "both" or side == "both")) and under or nil
    local s = shellOf[frame]
    -- Asked again for the same shape on a frame that hasn't changed (a cast bar
    -- sliding down keeps calling this), the layout already drawn stands. The
    -- fill's masks may have moved since, so the layers copying them still follow.
    if sl.laid and slantSame(sl, frame, s, side, cut, ref, under) then
        sl.ref = ref
        for _, clip in ipairs(sl.clips) do Style.ResyncMasks(clip.tex) end
        return
    end
    sl.side, sl.cut, sl.ref, sl.under = side, cut, ref, under
    if s and not shellStands(s, frame, side, cut, ref, under) then Style.LayoutShell(s) else Style.LayoutSlant(frame) end
    sl.laid = slantNote(sl, frame, s, side, cut, ref, under)
end

-- Textures laid over another one (Style.ClipLike): source texture -> { [over] = true },
-- and each follower's source, so a second ClipLike moves it.
local likeOf = setmetatable({}, { __mode = "k" })
local likeSource = setmetatable({}, { __mode = "k" })

-- Takes a texture's clip off a frame, with the masks that clip put on it.
local function unclip(frame, tex)
    local sl = slantOf[frame]
    if not sl then return end
    for i, had in ipairs(sl.clips) do
        if had.tex == tex then
            for _, m in pairs(had.masked or {}) do tex:RemoveMaskTexture(m) end
            for _, m in pairs(had.stopped or {}) do tex:RemoveMaskTexture(m) end
            table.remove(sl.clips, i)
            sl.laid = false
            return
        end
    end
end

-- inset: the line the texture stays inside. until (optional): a deeper line it
-- stops at, making it a strip between the two (a name, or a function
-- returning one). only (optional): "left" or "right" for a piece that belongs
-- to one end, so the other end never masks it (a texture takes at most three
-- masks, and both ends' pairs would be four). Clipping a texture again on the
-- same frame moves its clip: the masks are shared per line and end, so a
-- second clip would put the same mask on it twice.
function Style.Clip(frame, tex, inset, until_, only)
    local sl = slantOf[frame]
    if not sl then
        sl = { clips = {} }
        slantOf[frame] = sl
    end
    sl.laid = false
    local found
    for _, had in ipairs(sl.clips) do
        if had.tex == tex then
            had.inset, had.until_, had.only = inset, until_, only
            clipOf[tex] = { frame = frame, clip = had }
            found = true
            break
        end
    end
    if not found then
        local clip = { tex = tex, inset = inset, until_ = until_, only = only }
        sl.clips[#sl.clips + 1] = clip
        clipOf[tex] = { frame = frame, clip = clip }
    end
    -- Textures laid over this one follow it, also when it was clipped only after
    -- they asked: a fill clipped later (an end turned angled, a bar used again)
    -- left them square. One moved to another frame leaves the old one, or it
    -- would wear both frames' masks.
    local like = likeOf[tex]
    if like then
        for over in pairs(like) do
            local was = clipOf[over]
            if was and was.frame ~= frame then unclip(was.frame, over) end
            Style.Clip(frame, over, inset, until_, only)
        end
    end
end

-- Move a texture's clip to other named lines. Pass only the fields that change.
-- Textures laid over it (Style.ClipLike) move with it.
function Style.ClipSpan(tex, inset, until_, only)
    local c = clipOf[tex]
    if not c then return end
    local clip = c.clip
    local sl = slantOf[c.frame]
    if sl then sl.laid = false end
    if inset ~= nil then clip.inset = inset end
    if until_ ~= nil then clip.until_ = until_ end
    if only ~= nil then clip.only = only end
    for over in pairs(likeOf[tex] or {}) do Style.ClipSpan(over, inset, until_, only) end
    return clip.inset, clip.until_
end

-- Clips a texture laid over another (a bar's fill) the same way, now and at
-- every layout. If tex isn't clipped yet, over takes the clip as soon as tex
-- does, and follows it from then on.
function Style.ClipLike(over, tex)
    local old = likeSource[over]
    if old and old ~= tex and likeOf[old] then likeOf[old][over] = nil end
    likeSource[over] = tex
    likeOf[tex] = likeOf[tex] or setmetatable({}, { __mode = "k" })
    likeOf[tex][over] = true
    local c = clipOf[tex]
    if not c then return end
    -- Asked again, it follows the fill's clip as it is now (Style.Clip keeps one
    -- entry per texture and frame).
    local was = clipOf[over]
    if was and was.frame ~= c.frame then unclip(was.frame, over) end
    Style.Clip(c.frame, over, c.clip.inset, c.clip.until_, c.clip.only)
    Style.LayoutSlant(c.frame)
end

-- Marks a clipped texture as lying at one end ("left" or "right": a side edge
-- or its corners), no more than a corner's width in. The other end's cut
-- never reaches it, so it isn't masked there, unless the frame is too narrow
-- to be sure (LayoutSlant).
function Style.Near(frame, tex, end_)
    if not end_ then return end
    local sl = slantOf[frame]
    sl.laid = false
    for i = #sl.clips, 1, -1 do
        local clip = sl.clips[i]
        if clip.tex == tex then clip.near = end_ return end
    end
end

-- A square bottom-right corner cut off at 45 degrees (the tooltip cards, their
-- value tiles and icons). One mask per frame, sized to the cut and pinned to
-- that corner; stretched with CLAMP its solid top row and left column carry on
-- along the frame, so only the corner is cut. Each texture handed in takes the
-- mask once (a texture holds at most three). size 0 or less: no cut.
Style.CUT_MASK = DUI.MEDIA .. "mask-cut-br.png"
local cutOf = setmetatable({}, { __mode = "k" }) -- frame -> { mask, on = { [tex] = true } }

function Style.CutCorner(frame, size, ...)
    local c = cutOf[frame]
    if not c then
        c = { mask = frame:CreateMaskTexture(), on = setmetatable({}, { __mode = "k" }) }
        cutOf[frame] = c
    end
    for i = 1, select("#", ...) do
        local tex = select(i, ...)
        if type(tex) == "table" and not c.on[tex] then
            c.on[tex] = true
            tex:AddMaskTexture(c.mask)
        end
    end
    local m = c.mask
    m:ClearAllPoints()
    if type(size) == "number" and size > 0 then
        m:SetTexture(Style.CUT_MASK, "CLAMP", "CLAMP")
        m:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        m:SetSize(size, size)
    else
        -- Solid white cuts nothing (a zero-size mask cut everything in game).
        m:SetTexture(WHITE, "CLAMP", "CLAMP")
        m:SetAllPoints(frame)
    end
    c.size = size
    return m
end

function Style.GetCut(frame)
    local c = cutOf[frame]
    return c and c.size or 0
end

-- The same cut on a frame's shell: every piece that reaches that corner,
-- its shadow included, so the shadow stops where the cut starts.
function Style.CutShell(frame, size)
    local s = shellOf[frame]
    if not s then return end
    local b, band, sh, f = s.border, s.band, s.shadow, s.fillet
    Style.CutCorner(frame, size, s.bg, s.bevelBottom, s.slantFill and s.slantFill.right,
        b.BOTTOM, b.RIGHT, b.BOTTOMRIGHT, band.BOTTOM, band.RIGHT, band.BOTTOMRIGHT,
        sh.BOTTOM, sh.RIGHT, sh.BOTTOMRIGHT, f.BOTTOMRIGHT, s.bandCap.BOTTOMRIGHT)
    -- The bottom's stop pieces (a gradient accent of three or more colors).
    for _, tex in ipairs({ b.BOTTOM, band.BOTTOM }) do
        local pieces = Style.EdgePieces(tex)
        if pieces then Style.CutCorner(frame, size, unpack(pieces)) end
    end
    -- The border glow's rings are cut with the shadow.
    for _, set in pairs(s.glow or {}) do
        if type(set) == "table" and set.BOTTOMRIGHT then
            Style.CutCorner(frame, size, set.BOTTOM, set.RIGHT, set.BOTTOMRIGHT)
            local pieces = Style.EdgePieces(set.BOTTOM)
            if pieces then Style.CutCorner(frame, size, unpack(pieces)) end
        end
    end
    -- The border along the cut itself, without it the outline and band
    -- stopped where the corner was cut away.
    if not s.cutEdge and b.BOTTOM then
        local outline = s:CreateLine(nil, "BORDER", nil, 0)
        outline:SetTexture(WHITE)
        local line = s:CreateLine(nil, "BORDER", nil, 1)
        line:SetTexture(WHITE)
        s.cutEdge = { outline = outline, band = line }
        Style.PaintShellColors(s)
    end
    layoutCutEdge(s, size)
end

-- One mask per owner, kind ("clip": a clip's own line; "stop": a strip's far
-- side), line and end, found without building a key string since this runs
-- for every clip at every layout.
local function maskFor(owner, kind, line, end_)
    local set = masksOf[owner]
    if not set then
        set = { clip = {}, stop = {} }
        masksOf[owner] = set
    end
    local byLine = set[kind][line]
    if not byLine then
        byLine = {}
        set[kind][line] = byLine
    end
    local m = byLine[end_]
    if not m then
        m = owner:CreateMaskTexture()
        byLine[end_] = m
    end
    return m
end

-- A mask removed from a texture is also blanked. In game, a flight timer
-- switched to a straight end kept its cut even though RemoveMaskTexture had
-- run on every piece. Solid white cuts nothing.
local function blankMask(m)
    if not (m and m.cutting) then return end
    m:SetTexture(WHITE, "CLAMP", "CLAMP")
    m.cutting = false
end

local slantDepth = {} -- reused by every layout; only read inside it

-- What a slant's layout reads from its frame right now.
local function slantMeasure(frame, sl)
    local cut = sl.cut or 0
    local T = DUI.Pixel.Px(frame, Style.BorderPx(frame))
    local one = DUI.Pixel.Px(frame, 1)
    local ref = sl.ref
    local H = 1
    if ref then
        H = ref.height
    else
        -- A size can come back secret (a frame anchored to a secret text).
        local ok, h = pcall(frame.GetHeight, frame)
        if ok and type(h) == "number" and not isSecret(h) and h > 0 then H = h end
    end
    local slope = math.sqrt(H * H + cut * cut) / H
    -- A column sharing one line stretches its mask over the whole column: the
    -- 256 image. Otherwise the crisp size nearest the mask's width in pixels.
    local sharp = ref ~= nil or crispSize(4 * cut / one)
    -- A piece at one end (Style.Near) skips the other end's mask when the frame is
    -- wide enough that the mask's whole span (4x the cut, from a border's depth
    -- in) ends past the piece's reach (a corner's curve plus the border). A
    -- narrow frame (a combo pip) keeps every mask.
    local okW, W = pcall(frame.GetWidth, frame)
    local s = shellOf[frame]
    local reach = ((s and s.radius) or 0) + T + one
    local roomy = okW and type(W) == "number" and not isSecret(W)
        and W > reach + 4 * cut + 2 * T * slope
    return cut, T, one, ref, H, slope, sharp, roomy == true
end

-- Everything a layout of frame's slant reads, written into t. Returns how many
-- values, or nil when the layout can't be judged by them (a mask shared with
-- another frame, which that frame's layout may have moved).
local function relayInputs(t, frame, sl, cut, T, one, ref, H, _, sharp, roomy)
    t[1], t[2], t[3], t[4], t[5], t[6], t[7], t[8] = sl.side, cut, sl.under, T, one, H, sharp, roomy
    t[9], t[10], t[11], t[12], t[13] = lookGen, #sl.clips, ref and ref.frame, dropOf(ref, "left"), dropOf(ref, "right")
    local n, s = 13, shellOf[frame]
    for _, clip in ipairs(sl.clips) do
        local owner = clip.tex:GetParent()
        if owner ~= frame and owner ~= s then
            local up = owner and owner:GetParent()
            if up ~= frame and up ~= s then return nil end
        end
        local until_ = clip.until_
        if type(until_) == "function" then until_ = until_() end
        t[n + 1], t[n + 2], t[n + 3], t[n + 4], t[n + 5] = clip.tex, clip.inset, until_, clip.only, clip.near
        n = n + 5
    end
    return n
end
-- What each frame's last slant layout was made from (Style.RelaySlant).
local relaySig = setmetatable({}, { __mode = "k" })
local relayNow = {}

function Style.LayoutSlant(frame)
    local sl = slantOf[frame]
    if not sl then return end
    sl.laid = false
    local side = sl.side
    local cut, T, one, ref, H, slope, sharp, roomy = slantMeasure(frame, sl)
    -- How far inside the edge each kind of clip's line sits, measured square to
    -- the cut and turned into a horizontal shift: the outline itself, the heavy
    -- band (a pixel in), its inner line (a pixel short of the contents) and the
    -- contents (a border's width in).
    local depth = slantDepth
    depth.outer, depth.band, depth.line, depth.inner = 0, one, T - one, T
    for _, clip in ipairs(sl.clips) do
        local owner = clip.tex:GetParent()
        clip.masked = clip.masked or {}
        clip.stopped = clip.stopped or {}
        local until_ = clip.until_
        if type(until_) == "function" then until_ = until_() end
        -- Take off the masks of an end that stopped cutting first, so a texture
        -- at its limit of three can trade one end's mask for the other's.
        for _, end_ in ipairs(ENDS) do
            if not cutsAt(clip, side, roomy, end_) then
                if clip.stopped[end_] then
                    clip.tex:RemoveMaskTexture(clip.stopped[end_])
                    clip.stopped[end_] = nil
                end
                if clip.masked[end_] then
                    clip.tex:RemoveMaskTexture(clip.masked[end_])
                    clip.masked[end_] = nil
                end
            end
        end
        for _, end_ in ipairs(ENDS) do
            local active = cutsAt(clip, side, roomy, end_)
            -- A dropped end's line (ref.drop) spans less height at the same slope.
            local drop = ref and dropOf(ref, end_) or 0
            local spanH = H - drop
            local cutE = cut * spanH / H
            -- The far side of a strip, past the deeper line toward the edge. Clamped to
            -- black so nothing shows beyond the mask itself.
            local stop = until_ and maskFor(owner, "stop", until_, end_)
            if stop and active then
                -- A pixel past the deeper line, under what lies there. Two soft edges on one
                -- line each cover only part of that pixel, and whatever is behind the frame
                -- would show through.
                local d = ((depth[until_] or 0) + one) * slope
                stop:SetTexture(slantImage(true, end_, leans(sl.under, end_), sharp), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                stop.cutting = true
                stop:ClearAllPoints()
                local p = end_ == "right" and "RIGHT" or "LEFT"
                local q = end_ == "right" and "LEFT" or "RIGHT"
                local x = end_ == "right" and -(d + cutE) or (d + cutE)
                local rel = ref and ref.frame or frame
                stop:SetPoint(TOP_AT[q], rel, TOP_AT[p], x, -drop)
                if ref then
                    stop:SetSize(4 * cutE, spanH)
                else
                    stop:SetPoint(BOTTOM_AT[q], frame, BOTTOM_AT[p], x, 0)
                    stop:SetWidth(4 * cut)
                end
                if clip.stopped[end_] ~= stop then
                    if clip.stopped[end_] then clip.tex:RemoveMaskTexture(clip.stopped[end_]) end
                    clip.tex:AddMaskTexture(stop)
                    clip.stopped[end_] = stop
                end
            elseif clip.stopped[end_] then
                clip.tex:RemoveMaskTexture(clip.stopped[end_])
                clip.stopped[end_] = nil
            end
            local mask = maskFor(owner, "clip", clip.inset, end_)
            if active then
                local d = (depth[clip.inset] or 0) * slope
                mask:SetTexture(slantImage(false, end_, leans(sl.under, end_), sharp), "CLAMP", "CLAMP")
                mask.cutting = true
                mask:ClearAllPoints()
                local top, bottom = TOP_AT[end_], BOTTOM_AT[end_]
                local x = end_ == "right" and -d or d
                if ref then
                    mask:SetPoint(top, ref.frame, top, x, -drop)
                    mask:SetSize(4 * cutE, spanH)
                else
                    mask:SetPoint(top, frame, top, x, 0)
                    mask:SetPoint(bottom, frame, bottom, x, 0)
                    mask:SetWidth(4 * cut)
                end
                if clip.masked[end_] ~= mask then
                    if clip.masked[end_] then clip.tex:RemoveMaskTexture(clip.masked[end_]) end
                    clip.tex:AddMaskTexture(mask)
                    clip.masked[end_] = mask
                end
            elseif clip.masked[end_] then
                clip.tex:RemoveMaskTexture(clip.masked[end_])
                clip.masked[end_] = nil
            end
            -- (Only an end that's straight now: masks are shared between clips, and one
            -- clip skipping an end doesn't mean the others do.)
            if side ~= end_ and side ~= "both" then
                blankMask(mask)
                blankMask(stop)
            end
        end
    end
    for _, clip in ipairs(sl.clips) do
        if Style.ResyncMasks then Style.ResyncMasks(clip.tex) end
    end
    local rec = relaySig[frame] or {}
    relaySig[frame] = rec
    rec.n = relayInputs(rec, frame, sl, cut, T, one, ref, H, slope, sharp, roomy)
end

-- Lays a slant out again after its frame was resized (a name tab fitted to a
-- new name, a loot row), unless nothing the layout reads has changed since the
-- last one. The masks hang off the frame's own corners, so a new width alone
-- carries them along. A target swap used to re-lay every mask of the name tab.
function Style.RelaySlant(frame)
    local sl = slantOf[frame]
    if not sl then return end
    local rec = relaySig[frame]
    if rec and rec.n then
        local n = relayInputs(relayNow, frame, sl, slantMeasure(frame, sl))
        local same = n == rec.n
        for i = 1, same and n or 0 do
            if relayNow[i] ~= rec[i] then same = false; break end
        end
        if same then
            -- Textures copying these masks (Style.ClipLike) may have moved since.
            for _, clip in ipairs(sl.clips) do Style.ResyncMasks(clip.tex) end
            return
        end
    end
    Style.LayoutSlant(frame)
end

-- Angles a bar fill's moving edge to match its frame's slant, so a partly
-- full bar keeps its silhouette. side is the end the fill grows toward
-- ("right" for a normal fill, "left" for a reversed one) or nil for a square
-- edge. cut is the angled width over the bar's own height.
local fillMask = setmetatable({}, { __mode = "k" })
local fillOver = setmetatable({}, { __mode = "k" }) -- bar -> { [tex] = true } (Style.FollowFill)
local overMask = setmetatable({}, { __mode = "k" }) -- overlay texture -> the fill's mask it carries

-- The angled moving edge on tex, following the edge of anchor (the fill whose
-- rect tex shares). m is the mask from last time, or nil. Returns it.
local function angleEdge(owner, tex, anchor, m, side, cut, under)
    if not side or not cut or cut <= 0 then
        if m and m.added then
            tex:RemoveMaskTexture(m)
            m.added = false
            blankMask(m)
        end
        return m
    end
    m = m or owner:CreateMaskTexture()
    local p = side == "right" and "RIGHT" or "LEFT"
    m:SetTexture(slantImage(false, side, under == true, fillEdgeSize(owner, cut)), "CLAMP", "CLAMP")
    m.cutting = true
    m:ClearAllPoints()
    m:SetPoint("TOP" .. p, anchor, "TOP" .. p, 0, 0)
    m:SetPoint("BOTTOM" .. p, anchor, "BOTTOM" .. p, 0, 0)
    m:SetWidth(4 * cut)
    m.side, m.cut, m.under = side, cut, under == true
    if not m.added then
        tex:AddMaskTexture(m)
        m.added = true
    end
    return m
end

-- A layer kept inside its bar's rectangle wears one more mask for it
-- (Style.SameMasks), while it has room for one.
local insideMask = setmetatable({}, { __mode = "k" }) -- fill -> its rectangle as a mask
Style.MASK_SOLID = DUI.MEDIA .. "mask-solid.png"
local insideOn = setmetatable({}, { __mode = "k" })   -- layer -> the rectangle mask it wears

-- An overlay carries the fill's mask while the fill has one.
local function shareEdge(tex, m)
    local want = (m and m.added) and m or nil
    local has = overMask[tex]
    if has == want then return end
    if has then tex:RemoveMaskTexture(has) end
    if want then
        -- The angled end comes first: with three masks already, the rectangle goes.
        local inside = insideOn[tex]
        if inside and tex:GetNumMaskTextures() >= 3 then
            tex:RemoveMaskTexture(inside)
            insideOn[tex] = nil
        end
        tex:AddMaskTexture(want)
    end
    overMask[tex] = want
end

-- under (optional, true): the edge leans the other way with its bottom ahead
-- (an end leaning under, as in Style.Slant).
function Style.AngleFill(bar, side, cut, under)
    local fill = bar:GetStatusBarTexture()
    fillMask[bar] = angleEdge(bar, fill, fill, fillMask[bar], side, cut, under)
    -- Layers laid over the fill (Style.FollowFill) get it too.
    local over = fillOver[bar]
    if over then
        for tex in pairs(over) do shareEdge(tex, fillMask[bar]) end
    end
    if DUI.BarFx then DUI.BarFx.Angled(bar) end
end

-- A bar that glides. The client moves a fill one whole unit of its bar's own scale
-- at a time and draws its hard end on whole pixels, so a long time ticks down. At an
-- eighth of the scale, eight times the size and with its last pixel fading out, it
-- glides (both are needed). Offsets and sizes on such a bar are in its small units
-- (Style.BarUnits to one normal one); texts and frames on it are kept at normal size
-- by Style.FullSize, their own offsets too.
do -- its own locals: the file is near Lua's limit of 200
local FINE = 8
local SOFT_END = DUI.MEDIA .. "mask-soft-end.png"
local SOFT_PX = 8 -- the mask's width in screen pixels; the image fades over its last eighth
local fineBars = setmetatable({}, { __mode = "k" }) -- bar -> { on, fill, scaled, parts }
local fullOn = setmetatable({}, { __mode = "k" })   -- part -> the bar it is kept full size on

function Style.BarUnits(bar)
    local f = fineBars[bar]
    return f and f.scaled and FINE or 1
end

function Style.FullSize(bar, part)
    local was = fullOn[part]
    if was ~= bar then
        if was and fineBars[was] then fineBars[was].parts[part] = nil end
        fullOn[part] = bar
        local f = fineBars[bar]
        if not f then
            f = { parts = setmetatable({}, { __mode = "k" }) }
            fineBars[bar] = f
        end
        f.parts[part] = true
    end
    part:SetScale(Style.BarUnits(bar))
end

-- Changes a bar's scale and keeps it exactly where and as big as it was.
local function rescale(bar, f, on)
    local by = on and FINE or 1 / FINE
    f.scaled = on
    bar:SetScale(on and 1 / FINE or 1)
    local w, h = bar:GetWidth(true), bar:GetHeight(true)
    if type(w) == "number" and not DUI.IsSecret(w) and w > 0 then bar:SetWidth(w * by) end
    if type(h) == "number" and not DUI.IsSecret(h) and h > 0 then bar:SetHeight(h * by) end
    for i = 1, bar:GetNumPoints() do
        local point, rel, to, x, y = bar:GetPoint(i)
        if type(x) == "number" and type(y) == "number" and not DUI.IsSecret(x) and not DUI.IsSecret(y) then
            bar:SetPoint(point, rel, to, x * by, y * by)
        end
    end
    for part in pairs(f.parts) do part:SetScale(on and FINE or 1) end
end

-- inherits (true): a bar sitting on a fine one, which has the small scale already.
function Style.FineBar(bar, on, inherits)
    on = on and true or false
    local f = fineBars[bar]
    if not on and not (f and f.on) then return end
    if not f then
        f = { parts = setmetatable({}, { __mode = "k" }) }
        fineBars[bar] = f
    end
    local fill = bar:GetStatusBarTexture()
    if not fill then return end
    local m = fillMask[bar]
    local width = DUI.Pixel.Px(inherits and bar or bar:GetParent(), SOFT_PX) * (inherits and 1 or FINE)
    if f.on == on and f.fill == fill and (not on or f.width == width) then return end
    if not inherits and (f.scaled or false) ~= on then rescale(bar, f, on) end
    if f.fill and f.fill ~= fill and m and m.added then
        f.fill:RemoveMaskTexture(m)
        m.added = false
    end
    f.on, f.fill, f.width = on, fill, width
    fill:SetSnapToPixelGrid(not on)
    fill:SetTexelSnappingBias(on and 0 or 1)
    if on then
        m = m or bar:CreateMaskTexture()
        fillMask[bar] = m
        m:SetTexture(SOFT_END, "CLAMP", "CLAMP")
        m:SetSnapToPixelGrid(false)
        m:SetTexelSnappingBias(0)
        m:ClearAllPoints()
        m:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
        m:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
        m:SetWidth(width)
        if not m.added then
            fill:AddMaskTexture(m)
            m.added = true
        end
    elseif m and m.added then
        fill:RemoveMaskTexture(m)
        m.added = false
    end
    -- Everything laid over the fill fades out with it.
    for tex in pairs(fillOver[bar] or {}) do shareEdge(tex, m) end
    Style.ResyncMasks(fill)
    if DUI.BarFx then DUI.BarFx.Angled(bar, true) end
end
end

-- The colors a bar's fill was last painted with, kept for the bar styles
-- (the game can't tell a texture's gradient back). lo, hi are color objects
-- or { r, g, b }; a plain color is both ends.
local fillColors = setmetatable({}, { __mode = "k" }) -- fill texture -> { lo, hi }
local isSecret = DUI.IsSecret
-- A fill painted in more than two colors (the custom gradient accent) also
-- keeps the whole list, so Flow can roll every one of them.
local fillStops = setmetatable({}, { __mode = "k" })
local stopsBar = setmetatable({}, { __mode = "k" }) -- fill -> its bar, once it has worn pieces (Style.PaintBarStops)
local stopsPainting -- the bar Style.PaintBarStops, or the fill Style.PaintUnder, is painting the back of
local function noteRGB(tex, r1, g1, b1, r2, g2, b2, stops)
    if type(tex) ~= "table" then return end
    -- Any other paint takes a many-color fill's pieces off. Its own back,
    -- painted flat at the middle color, isn't what the fill shows.
    local owner = stopsBar[tex]
    if stopsPainting and (owner == stopsPainting or tex == stopsPainting) then return end
    if owner then Style.DropBarStops(owner, stops) end
    local kept = fillColors[tex]
    -- The ends may match while the colors between them changed.
    local changed = fillStops[tex] ~= stops
    fillStops[tex] = stops
    if isSecret(r1) or isSecret(g1) or isSecret(b1) or isSecret(r2) or isSecret(g2) or isSecret(b2)
        or type(r1) ~= "number" or type(r2) ~= "number" then
        if not kept and not changed then return end
        fillColors[tex] = nil
    else
        if kept then
            local a, b = kept[1], kept[2]
            if not changed and a[1] == r1 and a[2] == g1 and a[3] == b1 and b[1] == r2 and b[2] == g2 and b[3] == b2 then
                return
            end
            a[1], a[2], a[3], b[1], b[2], b[3] = r1, g1, b1, r2, g2, b2
        else
            fillColors[tex] = { { r1, g1, b1 }, { r2, g2, b2 } }
        end
    end
    if DUI.BarFx then DUI.BarFx.Painted(tex) end
end
local function unpackColor(c)
    if type(c) ~= "table" then return end
    if c.r ~= nil then return c.r, c.g, c.b end
    return c[1], c[2], c[3]
end
function Style.NoteFill(tex, lo, hi, stops)
    local r1, g1, b1 = unpackColor(lo)
    local r2, g2, b2 = unpackColor(hi or lo)
    noteRGB(tex, r1, g1, b1, r2, g2, b2, stops)
end
function Style.NoteFillRGB(tex, r, g, b) noteRGB(tex, r, g, b, r, g, b) end
function Style.FillColors(tex)
    local k = fillColors[tex]
    if k then return k[1], k[2] end
end
-- Every color of a fill painted in more than two, left to right, or nil.
function Style.FillStops(tex)
    return fillColors[tex] and fillStops[tex] or nil
end

-- A texture laid exactly over a bar's fill (it grows with it) and given the
-- fill's angled edge, now and at every AngleFill. It shares the fill's own
-- mask (same frame, same shape), so a bar's ten class layers use one mask,
-- not ten.
function Style.FollowFill(bar, tex)
    local fill = bar:GetStatusBarTexture()
    tex:SetAllPoints(fill)
    fillOver[bar] = fillOver[bar] or {}
    fillOver[bar][tex] = true
    shareEdge(tex, fillMask[bar])
end

function Style.GetFillMask(bar) return fillMask[bar] end

-- A frame over a bar for a layer that fades or that a secret answer shows and
-- hides. A texture painted as a gradient ignores SetAlpha and
-- SetAlphaFromBoolean, so its alpha has to go on the frame around it.
-- It shares the bar's level, so draw layers still decide what lies on top.
function Style.FadeGate(bar)
    local gate = CreateFrame("Frame", nil, bar)
    gate:SetAllPoints(bar)
    gate:SetFrameLevel(bar:GetFrameLevel())
    return gate
end

-- Layers that copy a fill's masks (Style.SameMasks), copied again whenever the
-- fill's masks change (its bar laid out, its angled end moved).
local sameOf = setmetatable({}, { __mode = "k" }) -- fill -> { [tex] = true }
function Style.ResyncMasks(fill)
    local set = sameOf[fill]
    if not set then return end
    for tex in pairs(set) do Style.SameMasks(tex, fill) end
end

-- Gives tex exactly the masks a bar's fill wears now, whatever made them (its
-- angled end, the bar's clipped ends, a slant added later), so a layer laid
-- over the fill is cut the same way. inside (true) is for a layer that isn't
-- the fill's size, such as a light pinned to its moving end: it is also cut
-- to the bar's rectangle, so it can't reach past a nearly empty fill. A fill
-- with three masks is cut at both ends already and a texture takes no fourth.
-- The masks a layer should wear, refilled by each call (no Lua runs inside the
-- mask calls, so one table serves every call).
local wantMasks = {}
function Style.SameMasks(tex, fill, inside)
    sameOf[fill] = sameOf[fill] or {}
    if inside == nil then inside = sameOf[fill][tex] == "inside" end
    sameOf[fill][tex] = inside and "inside" or true
    local want, n = wantMasks, 0
    -- Left over only if a call before this one errored part way.
    for m in pairs(want) do want[m] = nil end
    for i = 1, fill:GetNumMaskTextures() do
        local m = fill:GetMaskTexture(i)
        if m then want[m] = true; n = n + 1 end
    end
    -- A bar angled at both ends already gives its fill three masks: a clip at
    -- each end and the angled moving edge. The clip at the end the fill runs
    -- toward is the same line as that edge once the bar is full, so a layer
    -- kept inside the bar gives it up for the bar's rectangle; without it, a
    -- light pinned to an empty bar's end showed as a line in game.
    local edge = fillMask[fill:GetParent()]
    local clip = clipOf[fill] and clipOf[fill].clip
    if inside and n >= 3 and edge and edge.added and clip and clip.masked then
        local far = clip.masked[edge.side]
        if far and want[far] then
            want[far] = nil
            n = n - 1
        end
    end
    insideOn[tex] = nil
    if inside and n < 3 then
        local m = insideMask[fill]
        if not m then
            m = fill:GetParent():CreateMaskTexture()
            -- Clamped to black, so nothing shows beyond the mask itself. A
            -- large image, not the 8 x 8 square: the client blurs a stretched
            -- mask's edge by half a texel, and the square's blur showed a line
            -- of the fill along the top of a dark layer.
            m:SetTexture(Style.MASK_SOLID, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            -- The bar's rectangle, not the fill's: an empty fill has no width,
            -- and a light pinned to an empty bar's end showed past it in game.
            -- The fill always reaches the bar's far side, so the cut is the
            -- same while there is any fill.
            m:SetAllPoints(fill:GetParent())
            insideMask[fill] = m
        end
        want[m] = true
        insideOn[tex] = m
    end
    for i = tex:GetNumMaskTextures(), 1, -1 do
        local m = tex:GetMaskTexture(i)
        if m and not want[m] then tex:RemoveMaskTexture(m) else want[m or false] = nil end
    end
    for m in pairs(want) do
        if m then tex:AddMaskTexture(m) end
        want[m] = nil
    end
    -- AngleFill keeps moving the fill's own edge mask onto it from here.
    local edge = fillMask[fill:GetParent()]
    overMask[tex] = (edge and edge.added) and edge or nil
end

-- The fill's angled edge as AngleFill last set it: side, cut, and whether it
-- leans under (its bottom ahead). nil when square.
function Style.GetFillAngle(bar)
    local m = fillMask[bar]
    if m and m.added then return m.side, m.cut, m.under end
end

-- The back edge of a bar growing toward side ("right" or "left"), cut at the
-- same angle as AngleFill's moving edge so a band (a bar laid over the end of
-- another) keeps parallel sides. side nil or cut 0 makes it square again.
local trailMask = setmetatable({}, { __mode = "k" })

-- under (optional, true): leans the other way, like AngleFill's.
function Style.AngleTrail(bar, side, cut, under)
    local fill = bar:GetStatusBarTexture()
    local m = trailMask[bar]
    if not side or not cut or cut <= 0 then
        if m and m.added then
            fill:RemoveMaskTexture(m)
            m.added = false
        end
        return
    end
    if not m then
        m = bar:CreateMaskTexture()
        trailMask[bar] = m
    end
    local p = side == "right" and "LEFT" or "RIGHT"
    m:SetTexture(slantImage(true, side, under == true, fillEdgeSize(bar, cut)), "CLAMP", "CLAMP")
    m:ClearAllPoints()
    m:SetPoint("TOP" .. p, fill, "TOP" .. p, 0, 0)
    m:SetPoint("BOTTOM" .. p, fill, "BOTTOM" .. p, 0, 0)
    m:SetWidth(4 * cut)
    if not m.added then
        fill:AddMaskTexture(m)
        m.added = true
    end
end

-- Bars and separators

local barBack = setmetatable({}, { __mode = "k" })

-- Every bar's fill follows the Bar texture setting: Daylight UI's by default, or a
-- shared one. Bars are tracked weakly so they follow a change. "seamless" ones
-- (heal prediction, continuing another bar) keep Daylight UI's seamless fill while the
-- setting is Daylight UI's.
local fills = setmetatable({}, { __mode = "k" }) -- bar or texture -> "fill" | "seamless"
local slotOf = setmetatable({}, { __mode = "k" }) -- bar or texture -> its slot (Media.RegisterSlot)

local function pick(slot, generalKey)
    return (slot and DUI.Media and DUI.Media.Pick(slot)) or general()[generalKey]
end

-- The bar texture a slot shows: its own pick, else the Appearance one
-- ("daylight" = Daylight UI's, or "lsm:<name>"). With no slot, the Appearance one.
function Style.BarKey(slot) return pick(slot, "barTexture") end
function Style.BackKey(slot) return pick(slot, "barBack") end

-- A shared texture picked for a slot's fill, or nil while it's Daylight UI's.
function Style.SharedBar(slot)
    return DUI.Media and DUI.Media.Fetch("statusbar", Style.BarKey(slot))
end
function Style.SharedBack(slot)
    return DUI.Media and DUI.Media.Fetch("statusbar", Style.BackKey(slot))
end

function Style.BarFile(kind, slot)
    local shared = Style.SharedBar(slot)
    if shared then return shared end
    return kind == "seamless" and Style.BAR.seamless or Style.BAR.fill
end

-- The empty part behind a bar's fill: Daylight UI's, or a shared texture.
function Style.BackFile(slot)
    return Style.SharedBack(slot) or Style.BAR.back
end

local gradFills = setmetatable({}, { __mode = "k" }) -- bar -> true when filled with the Daylight gradient

-- What a bar style lays over flat colors so they keep the bar's texture (in
-- MOD), or nil: a Daylight sweep bar shows its texture only when a shared one
-- is picked. Whether the bar wears the sweep comes second.
function Style.BarGrainOf(bar)
    if gradFills[bar] then return Style.SharedBar(slotOf[bar]), true end
    return Style.BarFile(fills[bar], slotOf[bar]), false
end

local gradGrain = setmetatable({}, { __mode = "k" }) -- bar -> the picked bar texture laid over its gradient

-- The client draws a MOD texture at full strength whatever its own alpha or
-- its parents': a bar that faded out with its frame left a picked bar
-- texture's shading tinting the world where it was. So such a layer follows
-- its bar's alpha by hand (Style.FollowMods, after each fade step and screen
-- dim): it can't be eased, so it goes once the bar is mostly faded.
Style.MOD_SHADING_MIN = 0.5
local barStops = setmetatable({}, { __mode = "k" })  -- bar -> { pieces, halves, stops, on, vertical, ends }
local modBars = setmetatable({}, { __mode = "k" })   -- bar -> the alpha its MOD layers were last given, false before
local modShading = setmetatable({}, { __mode = "k" }) -- bar -> { [texture] = wanted }

local alphaCaps = setmetatable({}, { __mode = "k" }) -- frame -> the most its secret alpha can be

-- A frame whose alpha comes from a secret (SetAlphaFromBoolean on a range answer)
-- hides every alpha under it. Its painter knows the most it can be (its fade), and
-- says so here; nil once its alpha is plain again.
function Style.AlphaCap(frame, cap)
    if type(frame) ~= "table" then return end
    alphaCaps[frame] = (type(cap) == "number" and not isSecret(cap)) and cap or nil
end

-- The bar's alpha on screen, or nil while the client keeps it secret (it
-- then returns nothing).
-- When the client keeps it secret, it's worked out up the parents: each plain alpha,
-- a frame's cap in place of a secret one, and 1 where nothing is known, so it never
-- reads lower than it is. nil only when no frame on the way says anything.
local function modStrength(bar)
    local a = bar:GetEffectiveAlpha()
    if type(a) == "number" and not isSecret(a) then return a end
    local k, known, r = 1, false, bar
    while type(r) == "table" do
        local cap = alphaCaps[r]
        if cap then
            k, known = k * cap, true
        else
            local own = r:GetAlpha()
            if type(own) == "number" and not isSecret(own) then k = k * own end
        end
        if r.IsIgnoringParentAlpha and r:IsIgnoringParentAlpha() == true then break end
        r = r:GetParent()
    end
    return known and k or nil
end

local function paintPieces(e)
    local ends = e.ends
    if not ends then return end
    local orientation = e.vertical and "VERTICAL" or "HORIZONTAL"
    for i, t in ipairs(e.pieces) do
        local c = ends[i]
        if c then Style.Gradient(t, orientation, c[1], c[2], c[3], 1, c[4], c[5], c[6], 1) end
    end
end

local function applyMods(bar, k)
    modBars[bar] = k
    local list = modShading[bar]
    if list then
        for t, on in pairs(list) do t:SetShown(on and k >= Style.MOD_SHADING_MIN) end
    end
end

-- A MOD texture carrying a bar texture's shading, shown or not by its painter:
-- it stays hidden while its bar is mostly faded.
function Style.ShowModShading(t, bar, on)
    local list = modShading[bar]
    if not list then
        list = setmetatable({}, { __mode = "k" })
        modShading[bar] = list
    end
    list[t] = on == true
    if modBars[bar] == nil then modBars[bar] = false end
    t:SetShown(on == true and (modStrength(bar) or 1) >= Style.MOD_SHADING_MIN)
end

-- Takes a layer off its bar's MOD list once it's drawn in a normal blend: it
-- fades with its bar by itself, and the list would keep hiding it.
function Style.DropModShading(t, bar)
    local list = modShading[bar]
    if list then list[t] = nil end
end

-- Brings every shown bar's MOD layers to its alpha now. Only a bar whose alpha
-- changed is repainted.
function Style.FollowMods()
    for bar, last in pairs(modBars) do
        if bar:IsVisible() then
            local k = modStrength(bar)
            if k and k ~= last then applyMods(bar, k) end
        end
    end
end

-- The Daylight gradient keeps a shared bar texture the player picked, laid
-- over the sweep and multiplied in (MOD) so its shading shows in the sweep's
-- colors, the way a single-color bar shows it in that color. Daylight UI's own fill
-- uses the image alone. The layer carries the fill's angled edge and clip.
-- The client ignores masks on a MOD texture, so a multiplied layer showed past
-- the bar's angled ends, over the world behind it. Daylight UI's own textures
-- each have a shade copy (black, alpha = how dark): in a normal blend it
-- darkens exactly as multiplying by the gray would, and it keeps its masks.
-- Another addon's texture has no such copy and is still multiplied.
local SHADES = { silk = true, glass = true, tube = true, slant = true, brushed = true, grain = true }
function Style.ShadeOf(file)
    if type(file) ~= "string" or file:sub(1, #DUI.MEDIA) ~= DUI.MEDIA then return end
    local key = file:sub(#DUI.MEDIA + 1):match("^bar%-(%a+)%.tga$")
    if key and SHADES[key] then return DUI.MEDIA .. "bar-" .. key .. "-shade.tga" end
end

local function paintGrain(bar)
    local shared = gradFills[bar] and Style.SharedBar(slotOf[bar])
    local t = gradGrain[bar]
    if not shared then
        if t then Style.ShowModShading(t, bar, false) end
        return
    end
    if not t then
        local ok, what = pcall(bar.GetObjectType, bar)
        if not (ok and what == "StatusBar") then return end
        t = bar:CreateTexture(nil, "ARTWORK", nil, 7)
        Style.FollowFill(bar, t)
        Style.ClipLike(t, bar:GetStatusBarTexture())
        gradGrain[bar] = t
    end
    local shade = Style.ShadeOf(shared)
    t:SetTexture(shade or shared)
    t:SetBlendMode(shade and "BLEND" or "MOD")
    if shade then
        Style.DropModShading(t, bar)
        t:Show()
    else
        Style.ShowModShading(t, bar, true)
    end
end

local function paintFill(obj, kind)
    local file = gradFills[obj] and Style.GRADIENT_FILE or Style.BarFile(kind, slotOf[obj])
    local ok, what = pcall(obj.GetObjectType, obj)
    if ok and what == "StatusBar" then
        -- The fill texture itself, so its masks and clipping stay in place.
        local tex = obj:GetStatusBarTexture()
        if tex then tex:SetTexture(file) else obj:SetStatusBarTexture(file) end
    else
        obj:SetTexture(file)
    end
end

-- Restores a bar's fill texture to what its settings pick (and its gradient
-- grain), after a plugin that drew its own on it lets go (DaylightUI.API's
-- Paint). SetBarGradient alone skips a bar already in the requested state.
function Style.ResetBarFill(bar)
    if not (bar and fills[bar] ~= nil) then return end
    DUI.SafeCall(paintFill, bar, fills[bar])
    DUI.SafeCall(paintGrain, bar)
end

-- A status bar (or a plain fill texture) made elsewhere, given Daylight UI's fill.
-- slot (optional): the area's own pick it follows (Media.RegisterSlot).
function Style.TrackBar(obj, kind, slot)
    if type(obj) ~= "table" then return end
    fills[obj] = kind or "fill"
    if slot then slotOf[obj] = slot end
    paintFill(obj, fills[obj])
end

local function paintBack(bar)
    local back = barBack[bar]
    local slot = slotOf[bar]
    if back then back:SetTexture(Style.BackFile(slot and slot .. ".back")) end
end

-- Moves a bar (from Style.Bar or TrackBar) onto another slot's picks.
function Style.SetBarSlot(bar, slot)
    if type(bar) ~= "table" or slotOf[bar] == slot then return end
    slotOf[bar] = slot
    if fills[bar] then DUI.SafeCall(paintFill, bar, fills[bar]) end
    DUI.SafeCall(paintGrain, bar)
    DUI.SafeCall(paintBack, bar)
end

function Style.BarSlot(bar) return slotOf[bar] end

-- A bar's empty part made elsewhere (its own texture, not Style.Bar's), kept
-- on the background texture of a bar slot (its ".back") or General's.
local backs = setmetatable({}, { __mode = "k" }) -- texture -> bar slot or false
function Style.TrackBack(tex, slot)
    if type(tex) ~= "table" then return end
    backs[tex] = slot or false
    tex:SetTexture(Style.BackFile(slot and slot .. ".back"))
end

function Style.RetextureBars()
    for obj, kind in pairs(fills) do pcall(paintFill, obj, kind) end
    for bar in pairs(gradFills) do pcall(paintGrain, bar) end
    for bar in pairs(barBack) do pcall(paintBack, bar) end
    for tex, slot in pairs(backs) do pcall(tex.SetTexture, tex, Style.BackFile(slot and slot .. ".back")) end
end

-- kind: "seamless" for a bar that continues another (see above). slot
-- (optional): the area's own pick it follows (Media.RegisterSlot).
function Style.Bar(parent, kind, slot)
    local bar = CreateFrame("StatusBar", nil, parent)
    slotOf[bar] = slot
    bar:SetStatusBarTexture(Style.BarFile(kind, slot))
    fills[bar] = kind or "fill"
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(bar)
    barBack[bar] = back
    paintBack(bar)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    Style.SetBarColor(bar, 1, 1, 1)
    return bar
end

local function glide(bar, value)
    local interp = Enum and Enum.StatusBarInterpolation
    if interp then bar:SetValue(value, interp.ExponentialEaseOut) else bar:SetValue(value) end
end

-- Sets a bar's range.
function Style.SetBarRange(bar, lo, hi)
    bar:SetMinMaxValues(lo, hi)
end

-- Sets a bar's value, gliding to it when smooth bars are on. The client does
-- the easing, so a secret value is fine. instant snaps (e.g. unit changed).
function Style.SetBarValue(bar, value, instant)
    local g = general()
    if not instant and g.smoothBars and g.motion ~= false then glide(bar, value) else bar:SetValue(value) end
end

-- A fill growing in as its frame arrives. Motion effects off snaps it.
function Style.GlideBar(bar, value)
    if general().motion == false then bar:SetValue(value) else glide(bar, value) end
end

function Style.BarBack(bar) return barBack[bar] end

-- How solid a bar's empty part is, when its area lets the player pick (nil puts
-- back Style.BAR_BACK_ALPHA). A texture has one alpha in this client, shared with
-- its vertex color, so every paint of the empty part carries this one.
local backAlpha = setmetatable({}, { __mode = "k" })
function Style.BackAlphaOf(bar) return backAlpha[bar] or Style.BAR_BACK_ALPHA end
function Style.SetBackAlpha(bar, a)
    backAlpha[bar] = a
    local back = barBack[bar]
    if back then back:SetAlpha(Style.BackAlphaOf(bar)) end
end

-- Cuts the track behind a bar's fill at the bar's own end, at the angle the
-- fill wears (Style.AngleFill, same arguments). A full bar then ends in one
-- clean slant instead of the fill's cut lying over a square corner of track.
local backMask = setmetatable({}, { __mode = "k" })
function Style.AngleBack(bar, side, cut, under)
    local back = barBack[bar]
    if not back then return end
    backMask[bar] = angleEdge(bar, back, bar, backMask[bar], side, cut, under)
end

-- Fills a bar with the Daylight gradient (the logo's blue to orange across it,
-- the empty part in its purple), or back to Daylight UI's fill (on = false, and the
-- caller colors it again). The texture survives a bar texture change, and a
-- picked shared one lies over it (paintGrain). With General > Gradients off,
-- on paints Daylight UI's fill flat in the sweep's purple (Style.FlatSweep). Returns
-- whether the sweep is on; only then should the caller paint the fill white
-- (white over Daylight UI's plain fill would be a white bar).
function Style.FlatSweep()
    local m = Style.GRADIENT_MID
    return m[1], m[2], m[3]
end

function Style.SetBarGradient(bar, on)
    local flat = on and DUI.Gradients and DUI.Gradients.Flat()
    on = (on and not flat) and true or nil
    if flat then Style.SetBarColor(bar, Style.FlatSweep()) end
    if gradFills[bar] == on then return on == true end
    gradFills[bar] = on
    DUI.SafeCall(paintFill, bar, fills[bar] or "fill")
    DUI.SafeCall(paintGrain, bar)
    if on then
        bar:SetStatusBarColor(1, 1, 1, 1)
        Style.NoteFillRGB(bar:GetStatusBarTexture(), 1, 1, 1)
        local back, m = barBack[bar], Style.GRADIENT_MID
        if back then
            local k = Style.BAR_BACK_DIM
            back:SetVertexColor(m[1] * k, m[2] * k, m[3] * k, Style.BackAlphaOf(bar))
        end
    end
    return on == true
end

-- Colors the fill, and the empty part as a dim, transparent version of it.
function Style.SetBarColor(bar, r, g, b)
    bar:SetStatusBarColor(r, g, b, 1)
    Style.NoteFillRGB(bar:GetStatusBarTexture(), r, g, b)
    local back = barBack[bar]
    if back then
        local k = Style.BAR_BACK_DIM
        back:SetVertexColor(r * k, g * k, b * k, Style.BackAlphaOf(bar))
    end
end

-- Colors a bar flat just before a gradient goes over it. The flat color isn't noted:
-- a bar painted again in the colors it has would count as two changes, and its
-- animated style would be rebuilt for each.
function Style.PaintUnder(bar, paint, r, g, b)
    stopsPainting = bar:GetStatusBarTexture()
    DUI.SafeCall(paint or Style.SetBarColor, bar, r, g, b)
    stopsPainting = nil
end

-- A bar filled in the accent: the Daylight sweep's image, the class pair across
-- the fill (as Gradients.Paint lays a pair), or the single color, with the
-- empty part in the accent's middle. Returns whether it's a gradient.
-- paintBack colors the fill and empty part, as in Gradients.Paint (default
-- Style.SetBarColor).
function Style.PaintAccentBar(bar, paintBack)
    local kind = Style.AccentSweep()
    Style.SetBarGradient(bar, kind == "daylight")
    if kind == "daylight" then
        if paintBack then
            local m = Style.GRADIENT_MID
            paintBack(bar, m[1], m[2], m[3])
            bar:SetStatusBarColor(1, 1, 1, 1)
        end
        return true
    end
    local stops = Style.AccentStops()
    if stops then return Style.PaintBarStops(bar, stops, paintBack, "HORIZONTAL") end
    Style.ClearBarStops(bar)
    local paint = paintBack or Style.SetBarColor
    local lo, hi = Style.AccentPair()
    local tex = lo and CreateColor and bar:GetStatusBarTexture()
    if type(tex) ~= "table" or not tex.SetGradient then
        paint(bar, Style.Accent())
        return false
    end
    Style.PaintUnder(bar, paint, Style.Accent())
    bar:SetStatusBarColor(1, 1, 1, 1)
    Style.Gradient(tex, "HORIZONTAL", lo[1], lo[2], lo[3], 1, hi[1], hi[2], hi[3], 1)
    Style.NoteFill(tex, lo, hi)
    return true
end

-- A bar filled with three or more colors. A texture's own gradient has only
-- two ends, so pieces are laid over the fill, each a quarter of it in the
-- fill's own texture (so its shading stays) with its own two-color gradient.
-- They draw in a normal blend: the client ignores masks on a MOD texture, and
-- multiplied pieces ran past the bar's angled ends. A quarter can be pinned to the
-- fill without knowing its width (the fill's width comes from health, which is
-- secret): each piece hangs from the fill's corners, its middle, or the
-- middle of an invisible half. Three and five colors land exactly on the
-- quarters; four are read at the quarters, close to their thirds.
Style.STOP_PIECES = 4

local function stopsLayer(bar)
    local fx = DUI.BarFx
    return (fx and fx.FILL_SUB or -7)
end

-- Where piece i of n starts and ends along the fill, as anchor points: the
-- fill itself (0, 0.5, 1) or one of its two invisible halves (0.25, 0.75).
local function pinPiece(t, fill, halves, i, vertical)
    local lo, hi = (i - 1) / Style.STOP_PIECES, i / Style.STOP_PIECES
    local function at(x)
        if x == 0 then return fill, vertical and "BOTTOM" or "LEFT" end
        if x == 1 then return fill, vertical and "TOP" or "RIGHT" end
        if x == 0.5 then return fill, "CENTER" end
        return x < 0.5 and halves[1] or halves[2], "CENTER"
    end
    local a, ap = at(lo)
    local b, bp = at(hi)
    t:ClearAllPoints()
    if vertical then
        t:SetPoint("LEFT", fill, "LEFT")
        t:SetPoint("RIGHT", fill, "RIGHT")
        t:SetPoint("BOTTOM", a, ap)
        t:SetPoint("TOP", b, bp)
    else
        t:SetPoint("TOP", fill, "TOP")
        t:SetPoint("BOTTOM", fill, "BOTTOM")
        t:SetPoint("LEFT", a, ap)
        t:SetPoint("RIGHT", b, bp)
    end
end

-- A piece wears the fill's texture, but only its own stretch of it. Shown
-- whole, each piece had the texture's soft darker ends, and a dark line ran
-- across the bar at every join (seen in game).
local function cropPiece(t, i, vertical)
    local lo, hi = (i - 1) / Style.STOP_PIECES, i / Style.STOP_PIECES
    if vertical then
        t:SetTexCoord(0, 1, 1 - hi, 1 - lo)
    else
        t:SetTexCoord(lo, hi, 0, 1)
    end
end

local function buildStops(bar, vertical)
    local e = barStops[bar]
    local fill = bar:GetStatusBarTexture()
    if not e then
        e = { pieces = {}, halves = {} }
        -- Only anchors: hidden regions are still laid out.
        for i = 1, 2 do
            local h = bar:CreateTexture()
            h:Hide()
            e.halves[i] = h
        end
        fillOver[bar] = fillOver[bar] or {}
        for i = 1, Style.STOP_PIECES do
            local t = bar:CreateTexture(nil, "ARTWORK", nil, stopsLayer() + 1)
            t:SetTexture(fill:GetTexture() or WHITE)
            t:Hide()
            e.pieces[i] = t
            -- AngleFill moves the fill's angled edge onto it from now on.
            fillOver[bar][t] = true
            shareEdge(t, fillMask[bar])
        end
        barStops[bar] = e
    end
    if e.fill ~= fill or e.vertical ~= vertical then
        if e.fill then stopsBar[e.fill] = nil end
        e.fill, e.vertical = fill, vertical
        stopsBar[fill] = bar
        local h1, h2 = e.halves[1], e.halves[2]
        h1:ClearAllPoints()
        h2:ClearAllPoints()
        if vertical then
            h1:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT")
            h1:SetPoint("TOPRIGHT", fill, "RIGHT")
            h2:SetPoint("BOTTOMLEFT", fill, "LEFT")
            h2:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
        else
            h1:SetPoint("TOPLEFT", fill, "TOPLEFT")
            h1:SetPoint("BOTTOMRIGHT", fill, "BOTTOM")
            h2:SetPoint("TOPLEFT", fill, "TOP")
            h2:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
        end
        for i, t in ipairs(e.pieces) do
            pinPiece(t, fill, e.halves, i, vertical)
            cropPiece(t, i, vertical)
        end
    end
    return e
end

-- Shows the pieces while they're wanted and no bar style covers the fill
-- (Flow lays its own colors over all of it). The fill sits at the bottom of
-- its layer and the pieces just above it, under every overlay.
function Style.LayBarStops(bar)
    local e = barStops[bar]
    if not e then return end
    local on = e.on and not (DUI.BarFx and DUI.BarFx.FlowShown(bar))
    if on then
        local fill = bar:GetStatusBarTexture()
        fill:SetDrawLayer("ARTWORK", stopsLayer())
        local file = fill:GetTexture() or WHITE
        for i, t in ipairs(e.pieces) do
            t:SetTexture(file)
            cropPiece(t, i, e.vertical)
            t:SetDrawLayer("ARTWORK", stopsLayer() + 1)
            Style.SameMasks(t, fill)
        end
    end
    for _, t in ipairs(e.pieces) do t:SetShown(on == true) end
end

-- Takes the pieces off (another color was painted). Cheap on a bar that never
-- had them.
function Style.ClearBarStops(bar)
    local e = barStops[bar]
    if not (e and e.on) then return end
    e.on, e.stops, e.list = nil, nil, nil
    for _, t in ipairs(e.pieces) do t:Hide() end
end

-- From the fill's paint log: a paint that didn't hand over this bar's own
-- list of colors was another color.
function Style.DropBarStops(bar, stops)
    local e = barStops[bar]
    if e and e.on and stops ~= e.list then Style.ClearBarStops(bar) end
end

-- Fills a status bar along a list of { r, g, b } stops (already softened if
-- they should be), left to right, or bottom to top with "VERTICAL"; mirror
-- runs them the other way. paintBack(bar, r, g, b) colors the fill and the
-- empty part at the gradient's middle first (default Style.SetBarColor).
-- Returns true.
function Style.PaintBarStops(bar, stops, paintBack, orientation, mirror)
    local n = #stops
    local mr, mg, mb = Style.StopsAt(stops, 0.5)
    local tex = bar:GetStatusBarTexture()
    local paint = paintBack or Style.SetBarColor
    if n < 2 or not (CreateColor and type(tex) == "table" and tex.SetGradient) then
        Style.ClearBarStops(bar)
        paint(bar, mr, mg, mb)
        return true
    end
    local vertical = orientation == "VERTICAL"
    local first, last = stops[1], stops[n]
    if mirror then first, last = last, first end
    if n == 2 then
        Style.ClearBarStops(bar)
        Style.PaintUnder(bar, paint, mr, mg, mb)
        bar:SetStatusBarColor(1, 1, 1, 1)
        Style.Gradient(tex, orientation or "HORIZONTAL", first[1], first[2], first[3], 1, last[1], last[2], last[3], 1)
        Style.NoteFill(tex, first, last)
        return true
    end
    local e = buildStops(bar, vertical)
    -- The back is painted at the middle color without taking the pieces off.
    stopsPainting = bar
    paint(bar, mr, mg, mb)
    stopsPainting = nil
    bar:SetStatusBarColor(1, 1, 1, 1)
    -- Flow rolls every color: hand it the list in the order it runs.
    local list = stops
    if mirror then
        list = e.mirrored
        if not list or e.mirrorOf ~= stops then
            list = {}
            for i = n, 1, -1 do list[#list + 1] = stops[i] end
            e.mirrored, e.mirrorOf = list, stops
        end
    end
    -- Power bars repaint on every power change: the same colors again need nothing more.
    if e.on and e.list == list then return true end
    local q = Style.STOP_PIECES
    local ends = e.ends or {}
    e.ends = ends
    for i, t in ipairs(e.pieces) do
        local a, b = (i - 1) / q, i / q
        if mirror then a, b = 1 - a, 1 - b end
        local c = ends[i] or {}
        ends[i] = c
        c[1], c[2], c[3] = Style.StopsAt(stops, a)
        c[4], c[5], c[6] = Style.StopsAt(stops, b)
        t:SetVertexColor(1, 1, 1, 1)
    end
    -- In a normal blend they fade with their bar by themselves.
    paintPieces(e)
    e.on, e.stops, e.list = true, stops, list
    Style.NoteFill(tex, first, last, list)
    Style.LayBarStops(bar)
    return true
end

function Style.Separator(parent)
    local t = parent:CreateTexture(nil, "ARTWORK", nil, 7)
    DUI.Palette.Paint(t, "SetColorTexture", Style.BORDER, 0.9)
    return t
end

-- Text

local textSize = setmetatable({}, { __mode = "k" })

local fontOf = setmetatable({}, { __mode = "k" })

-- The text outline (Appearance): "OUTLINE" (thin), "THICKOUTLINE" or "" (none).
function Style.Outline()
    local o = general().textOutline
    return type(o) == "string" and o or "OUTLINE"
end

local flagsOf = setmetatable({}, { __mode = "k" })
-- A text's own shadow strength (DressText opts.shadow), for small text over busy art.
local shadowOf = setmetatable({}, { __mode = "k" })

local fontSlot = setmetatable({}, { __mode = "k" }) -- text -> its slot (Media.RegisterSlot)

-- Text inside a window (one with a window shell, Daylight UI's or a skinned game one)
-- follows the window text font, determined once when the text is created.
-- Stored here, never as a field, since writing on the game's frames taints them.
Style.WINDOW_SLOT = "windows.font"
local windows = setmetatable({}, { __mode = "k" })
function Style.MarkWindow(frame) windows[frame] = true end
local function windowSlotOf(frame)
    for _ = 1, 30 do
        if type(frame) ~= "table" then return nil end
        if windows[frame] then return Style.WINDOW_SLOT end
        local ok, parent = pcall(frame.GetParent, frame)
        frame = ok and parent or nil
    end
end
Style.WindowSlotOf = windowSlotOf

-- Puts a text on a slot's font (nil returns it to the Appearance font).
function Style.SetTextSlot(fs, slot)
    fontSlot[fs] = slot
    if textSize[fs] then Style.ApplyFont(fs) end
end

-- What each text was last given, for the repaint walk below.
local gaveFile = setmetatable({}, { __mode = "k" })
local gaveSize = setmetatable({}, { __mode = "k" })
local gaveFlags = setmetatable({}, { __mode = "k" })
local gaveShadow = setmetatable({}, { __mode = "k" })

-- Other alphabets. A font file only draws the letters it has, and most of the
-- bundled fonts have no Russian, Korean or Chinese ones, so a player's name in
-- those showed as boxes. The game's own text uses font families, one font per
-- alphabet, and Daylight UI does the same: the picked font draws Latin letters
-- (and Russian ones when it has them), the game's own fonts draw the rest.
-- A plain SetFont fixes a text's face for good (a font object set on it later
-- no longer changes it), so text styled here always goes through Style.SetFace.
Style.ALPHABETS = { "roman", "russian", "korean", "simplifiedchinese", "traditionalchinese" }
Style.ALPHABET_FONTS = {
    russian = "Fonts\\FRIZQT___CYR.TTF",
    korean = "Fonts\\2002.ttf",
    simplifiedchinese = "Fonts\\ARKai_T.ttf",
    traditionalchinese = "Fonts\\blei00d.TTF",
}
-- Font files that have the Russian alphabet, by lower-case file name.
Style.CYRILLIC = { ["frizqt___cyr.ttf"] = true }
for _, f in pairs(Style.FONTS) do
    if f.cyrillic == true and f.file then
        Style.CYRILLIC[string.match(string.lower(f.file), "([^\\/]+)$")] = true
    end
end

-- A Korean or Chinese client's own font draws its language itself (with
-- "Use my language's font" on, every pick is that font). Any other font
-- leaves those letters to the game's.
local CLIENT_ALPHABET = { koKR = "korean", zhCN = "simplifiedchinese", zhTW = "traditionalchinese" }

local function hasCyrillic(file)
    local name = string.match(string.lower(file), "([^\\/]+)$")
    return Style.CYRILLIC[name or ""] == true
end
Style.HasCyrillic = hasCyrillic

-- The client may hand a path back with other slashes or case.
local function samePath(a, b)
    if type(a) ~= "string" or type(b) ~= "string" then return false end
    return string.lower(string.gsub(a, "/", "\\")) == string.lower(string.gsub(b, "/", "\\"))
end

local families = {}   -- key -> family, or false when it couldn't be made
local familyCount = 0
local ourFamily = setmetatable({}, { __mode = "k" })

-- GetFontObjectForAlphabet can be unavailable for an alphabet on some client
-- builds. Keep its one guarded walk shared by family styling and face checks.
local function familyMembers(fam)
    local members = {}
    if fam and fam.GetFontObjectForAlphabet then
        for _, alphabet in ipairs(Style.ALPHABETS) do
            local ok, member = pcall(fam.GetFontObjectForAlphabet, fam, alphabet)
            if ok and type(member) == "table" and member ~= fam then
                members[#members + 1] = member
            end
        end
    end
    return members
end

-- The family for one font, size, outline and shadow, made once per session.
-- Sizes are kept to a quarter point, so a slider drag makes only a few (the
-- client never frees a font object). nil when the client can't make one.
-- color (optional, r g b) gives the family its own text color: a text takes a
-- font object's color with it, so a family shared by many texts has none.
function Style.FontFamily(file, size, flags, shadow, color)
    if type(CreateFontFamily) ~= "function" or type(file) ~= "string"
        or type(size) ~= "number" or size <= 0 then return nil end
    size = math.floor(size * 4 + 0.5) / 4
    flags, shadow = flags or "", shadow or 0
    local key = file .. "|" .. size .. "|" .. flags .. "|" .. shadow
    if color then key = key .. "|" .. color[1] .. "," .. color[2] .. "," .. color[3] end
    local fam = families[key]
    if fam ~= nil then return fam or nil end
    local client = CLIENT_ALPHABET[type(GetLocale) == "function" and GetLocale() or ""]
    local members = {}
    for i, alphabet in ipairs(Style.ALPHABETS) do
        local own = alphabet == "roman" or (alphabet == client and samePath(file, clientFont()))
            or (alphabet == "russian" and hasCyrillic(file))
        members[i] = { alphabet = alphabet, file = own and file or Style.ALPHABET_FONTS[alphabet],
                       height = size, flags = flags }
    end
    familyCount = familyCount + 1
    local ok, made = DUI.SafeReturn(CreateFontFamily, "DaylightUIFont" .. familyCount, members)
    if not (ok and made) then
        families[key] = false
        return nil
    end
    -- A family's shadow and color are its own and each member's, as the game's are.
    local function dress(obj)
        obj:SetShadowOffset(Style.TEXT_SHADOW[1], Style.TEXT_SHADOW[2])
        obj:SetShadowColor(0, 0, 0, shadow)
        if color then obj:SetTextColor(color[1], color[2], color[3]) end
    end
    dress(made)
    for _, member in ipairs(familyMembers(made)) do dress(member) end
    ourFamily[made] = true
    families[key] = made
    return made
end

-- True for a font family Daylight UI made. The game lists them with its own
-- font objects (GetFonts), and GameFonts leaves them alone.
function Style.OwnFamily(obj) return ourFamily[obj] == true end
function Style.EachFamily(fn)
    for fam in pairs(ourFamily) do fn(fam) end
end

-- Gives a text (or a message frame) a font through its family, so names in
-- other alphabets draw. Keeps the text's justification and color, which a
-- font object would reset. A plain face set elsewhere may outlive SetFontObject,
-- so keep the last check for those texts. GetFont can report any family member,
-- though, and SetFont would drop the family that supplies the fallback.
function Style.SetFace(fs, file, size, flags, shadow)
    Style.FollowDots(fs, file)
    local fam = Style.FontFamily(file, size, flags, shadow)
    if not (fam and fs.SetFontObject and fs.GetFontObject) then
        fs:SetFont(file, size, flags or "")
        return
    end
    if fs:GetFontObject() ~= fam then
        local justifyH = fs.GetJustifyH and fs:GetJustifyH()
        local justifyV = fs.GetJustifyV and fs:GetJustifyV()
        -- The color may be secret: only its type is looked at, then it's handed back.
        local r, g, b, a = fs:GetTextColor()
        fs:SetFontObject(fam)
        if type(justifyH) == "string" then fs:SetJustifyH(justifyH) end
        if type(justifyV) == "string" then fs:SetJustifyV(justifyV) end
        if type(r) == "number" then fs:SetTextColor(r, g, b, a) end
    end
    local now, height = fs:GetFont()
    if isSecret(now) or isSecret(height) then return end
    local familyFace = samePath(now, file)
    if not familyFace then
        for _, member in ipairs(familyMembers(fam)) do
            if member.GetFont then
                local memberFile = member:GetFont()
                if not isSecret(memberFile) and samePath(now, memberFile) then
                    familyFace = true
                    break
                end
            end
        end
    end
    if not familyFace or type(height) ~= "number" or math.abs(height - size) > 0.3 then
        fs:SetFont(file, size, flags or "")
    end
end

-- Gives a text the same font as another text of Daylight UI's, family included.
function Style.CopyFace(fs, from)
    local obj = from.GetFontObject and from:GetFontObject()
    if obj and ourFamily[obj] and fs.SetFontObject then
        if fs:GetFontObject() ~= obj then fs:SetFontObject(obj) end
        if samePath(fs:GetFont(), (from:GetFont())) then return end
    end
    fs:SetFont(from:GetFont())
end

-- A button from the game's templates carries a font object for each state,
-- and the client puts the matching one back on its label whenever the mouse
-- comes onto it or leaves, or it's enabled or disabled. This is one font
-- object with the label's look right now (face, size, outline, shadow, color),
-- for all three, so the label looks the same whichever one comes back.
local plainFaces, plainCount = {}, 0
function Style.ButtonFace(fs)
    local file, size, flags = fs:GetFont()
    local r, g, b = fs:GetTextColor()
    if isSecret(file) or isSecret(size) or isSecret(r) or isSecret(g) or isSecret(b) then return nil end
    if type(file) ~= "string" or type(size) ~= "number" or size <= 0 or type(r) ~= "number" then return nil end
    local shadow = gaveShadow[fs] or Style.TEXT_SHADOW[3]
    local color = { r, g, b }
    local fam = Style.FontFamily(file, size, flags, shadow, color)
    if fam then return fam end
    -- No font families in this client: a plain font object, Latin letters only.
    flags = flags or ""
    local key = file .. "|" .. size .. "|" .. flags .. "|" .. shadow .. "|" .. r .. "," .. g .. "," .. b
    local made = plainFaces[key]
    if made then return made end
    if type(CreateFont) ~= "function" then return nil end
    plainCount = plainCount + 1
    made = CreateFont("DaylightUIButtonFont" .. plainCount)
    made:SetFont(file, size, flags)
    made:SetShadowOffset(Style.TEXT_SHADOW[1], Style.TEXT_SHADOW[2])
    made:SetShadowColor(0, 0, 0, shadow)
    made:SetTextColor(r, g, b)
    ourFamily[made] = true
    plainFaces[key] = made
    return made
end

-- In a block of its own: this file is at Lua's limit of 200 locals.
do
-- A text whose font another addon sets itself: Daylight UI stops writing its
-- font, size, outline and shadow until it is released, then puts its own back.
local heldFonts = setmetatable({}, { __mode = "k" })
function Style.HoldFont(fs, held)
    held = held == true
    if (heldFonts[fs] == true) == held then return end
    heldFonts[fs] = held or nil
    if not held and textSize[fs] then Style.ApplyFont(fs) end
end

function Style.ApplyFont(fs)
    if heldFonts[fs] then return end
    local g = general()
    local file = fontOf[fs] or Style.FontFile(fontSlot[fs])
    local size, flags = (textSize[fs] or 12) * g.fontScale, flagsOf[fs] or Style.Outline()
    local shadow = g.textShadow == false and 0 or shadowOf[fs] or Style.TEXT_SHADOW[3]
    Style.SetFace(fs, file, size, flags, shadow)
    fs:SetShadowColor(0, 0, 0, shadow)
    gaveFile[fs], gaveSize[fs], gaveFlags[fs], gaveShadow[fs] = file, size, flags, shadow
end
end

-- A text kept for secrets only: Style.ClearSecret leaves it alone.
do
local secretOnly = setmetatable({}, { __mode = "k" })
function Style.KeepSecret(fs) secretOnly[fs] = true end

-- A text made with Style.Text that once showed a secret keeps reading as one
-- after it gets plain text again: its text and width come back secret (seen in
-- game). Pooled texts reused for plain words call this first. SetToDefaults
-- clears it but takes the font, shadow, justify and anchors with it: the font,
-- shadow and justify go back on here, and a true return tells the caller to
-- place the text again (left unanchored it draws nothing).
function Style.ClearSecret(fs)
    if secretOnly[fs] then return false end
    if type(fs.HasAnySecretAspect) ~= "function" or fs:HasAnySecretAspect() ~= true then return false end
    local justify = fs:GetJustifyH()
    local shown = fs:IsShown()
    fs:SetToDefaults()
    Style.ForgetDots(fs)
    fs:SetShown(shown == true)
    fs:SetShadowOffset(Style.TEXT_SHADOW[1], Style.TEXT_SHADOW[2])
    fs:SetDrawLayer("OVERLAY")
    if justify then fs:SetJustifyH(justify) end
    Style.ApplyFont(fs)
    return true
end
end

-- A General change repaints every text in every closed window once per slider
-- step, so only those whose result changed are written. Computed in full each
-- time so no setting can be missed here.
local function repaintFont(fs)
    local g = general()
    if gaveFile[fs] == (fontOf[fs] or Style.FontFile(fontSlot[fs]))
        and gaveSize[fs] == (textSize[fs] or 12) * g.fontScale
        and gaveFlags[fs] == (flagsOf[fs] or Style.Outline())
        and gaveShadow[fs] == (g.textShadow == false and 0 or shadowOf[fs] or Style.TEXT_SHADOW[3]) then return end
    Style.ApplyFont(fs)
end

-- Daylight UI's drop shadow alone (the Shadow setting), for text whose font stays the game's.
function Style.DressShadow(fs)
    fs:SetShadowOffset(Style.TEXT_SHADOW[1], Style.TEXT_SHADOW[2])
    fs:SetShadowColor(0, 0, 0, general().textShadow == false and 0 or Style.TEXT_SHADOW[3])
end

-- Applies Daylight UI's font, size, outline and shadow to a text not made with
-- Style.Text (the game's, a template's), and keeps them updated.
-- size nil keeps the size it had (Daylight UI's or the game's). opts: outline (flags
-- instead of the Outline setting, "" for an edit box), slot (a slot's font,
-- Media.RegisterSlot), untracked (set once, for text on the client's locked
-- aura buttons that a repaint must not touch), shadow (the shadow's strength
-- instead of the usual soft one, for small text over bright icons).
function Style.DressText(fs, size, opts)
    if type(fs) ~= "table" or type(fs.SetFont) ~= "function" then return end
    if size == nil then
        size = textSize[fs]
        if size == nil then
            local ok, _, current = pcall(fs.GetFont, fs)
            size = ok and type(current) == "number" and current or 12
        end
    end
    textSize[fs] = size
    flagsOf[fs] = opts and opts.outline or nil
    if opts and opts.slot then fontSlot[fs] = opts.slot end
    shadowOf[fs] = opts and opts.shadow or nil
    fs:SetShadowOffset(Style.TEXT_SHADOW[1], Style.TEXT_SHADOW[2])
    Style.ApplyFont(fs)
    if opts and opts.untracked then textSize[fs] = nil end
end

-- The size to dress a text again with, from the size it's drawn at now. A text
-- Daylight UI already sized is drawn at its own size times the Text size
-- setting, so handing that back to DressText would scale it again on every
-- pass and the text grows without end. Still at what Daylight UI gave it: its
-- own size. Changed since (the game or an addon set a new one): the new size.
function Style.DrawnSize(fs, drawn)
    if type(drawn) ~= "number" or isSecret(drawn) then return drawn end
    local gave, own = gaveSize[fs], textSize[fs]
    if type(gave) == "number" and type(own) == "number" and math.abs(drawn - gave) <= 0.3 then return own end
    return drawn
end

-- string.upper only raises plain A to Z, so accented and Cyrillic letters stay
-- small ("UNTERSTüTZER"). This raises the two-byte letters too: Latin-1
-- (German, French, Spanish...) and Russian.
local function raise(lead, b)
    local n = b:byte()
    if lead == "\195" and n >= 0xA0 and n <= 0xBE and n ~= 0xB7 then return lead .. string.char(n - 0x20) end
    if lead == "\208" and n >= 0xB0 and n <= 0xBF then return lead .. string.char(n - 0x20) end
    if lead == "\209" and n >= 0x80 and n <= 0x8F then return "\208" .. string.char(n + 0x20) end
    if lead == "\209" and n >= 0x90 and n <= 0x9F then return "\208" .. string.char(n - 0x10) end
    return lead .. b
end

-- Text in capitals, for headings shown in upper case.
function Style.Upper(text)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return text end
    return (string.gsub(string.upper(text), "([\195\208\209])([\128-\191])", raise))
end

-- font (optional): another font file, kept when the Appearance font changes,
-- or a slot name (Media.RegisterSlot) to follow that area's own pick. Text
-- inside one of Daylight UI's windows follows the window text font automatically.
function Style.Text(parent, size, justify, font)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    Style.OwnDots(fs)
    textSize[fs] = size
    if font and DUI.Media and DUI.Media.SLOTS[font] then
        fontSlot[fs] = font
    else
        fontOf[fs] = font
        fontSlot[fs] = windowSlotOf(parent)
    end
    fs:SetJustifyH(justify or "LEFT")
    -- Outline for crispness, plus a small soft drop shadow for depth.
    fs:SetShadowOffset(Style.TEXT_SHADOW[1], Style.TEXT_SHADOW[2])
    fs:SetShadowColor(0, 0, 0, Style.TEXT_SHADOW[3])
    Style.ApplyFont(fs)
    return fs
end

-- Layouts call this on every pass (a nameplate on every add), so a text whose
-- font, size, outline and shadow already match is left as it is.
function Style.SetTextSize(fs, size)
    textSize[fs] = size
    repaintFont(fs)
end

-- A text made with Style.Text gets its own font file (nil: back to the
-- Appearance font). Size, outline and shadow keep following the settings.
function Style.SetTextFont(fs, file)
    if fontOf[fs] == file then return end
    fontOf[fs] = file
    repaintFont(fs)
end

-- Removes a shell or FontString from the repaint sets, for pieces the client
-- owns and redraws itself (e.g. aura buttons). The font or shell already
-- applied is left as is.
function Style.Untrack(obj)
    if shells[obj] and DUI.ShellGlow then DUI.ShellGlow.Untracked(obj) end
    shells[obj] = nil
    textSize[obj] = nil
end

-- Repaints every shell in the new style: visible ones now, the rest when next
-- shown (there are many, mostly in closed windows).
local function visible(s)
    local ok, v = pcall(s.IsVisible, s)
    return not ok or v
end

function Style.RepaintAll()
    Style.PickFont()
    Style.RetextureBars()
    for s in pairs(shells) do
        if s.alwaysLayout or visible(s) then Style.LayoutShell(s) else s.dirty = true end
    end
    for fs in pairs(textSize) do repaintFont(fs) end
end

DUI.On("RepaintCore", Style.RepaintAll)

local function sameValue(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if b[k] ~= v then return false end end
    for k, v in pairs(b) do if a[k] ~= v then return false end end
    return true
end

-- Switching a section's global style off starts it from what General shows now,
-- so nothing jumps. Only values still at their default are copied: a value the
-- player (or a profile) already gave the section stays.
local function startFromGeneral(scope, lookPath)
    local mod = DUI:GetModule(scope)
    local defaults = mod and mod.defaults and DUI.DB.GetPath(mod.defaults, lookPath)
    local own, g = DUI:Get(scope, lookPath), general()
    if type(defaults) ~= "table" or type(own) ~= "table" or type(g) ~= "table" then return end
    local design = designOf(scope, lookPath)
    for _, k in ipairs(Style.LOOK_KEYS) do
        if design[k] == nil and sameValue(own[k], defaults[k]) and not sameValue(own[k], g[k]) then
            DUI:Set(scope, lookPath .. "." .. k, DUI.DB.Copy(g[k]))
        end
    end
end

local BACK_ONLY = { windowAlpha = true, windowTint = true, windowTintColor = true }
-- Keys that only recolor: the border's and the shadow's.
local BORDER_ONLY = { borderColor = true, borderCustom = true }
local SHADOW_ONLY = { shadowColor = true, shadowCustom = true }
-- The border glow's colors and strength: painted again, nothing moves.
local GLOW_ONLY = { glowColor = true, glowCustom = true, glowCustom2 = true, glowAlpha = true }

-- A section's own look changed: lay out just its shells (only the background
-- for an opacity or color), so dragging a slider never re-lays out every frame.
-- The ones not shown wait until they are.
DUI.On("SettingChanged", function(scope, path, value)
    if scope == "general" or type(path) ~= "string" then return end
    -- The change is to a section's look table (a reset) or one of its keys.
    local lookPath, key = path, nil
    local parent, last = path:match("^(.+)%.([^%.]+)$")
    if parent and isLook(scope, parent) then lookPath, key = parent, last end
    if not isLook(scope, lookPath) then return end
    if key == "global" and value == false then startFromGeneral(scope, lookPath) end
    for s in pairs(shells) do
        local sScope, sPath = Style.LookPath(s.opts.look or (type(s.opts.window) == "string" and s.opts.window) or nil)
        if sScope == scope and sPath == lookPath then
            if BACK_ONLY[key] then
                if s.bg then Style.PaintBack(s) end
            elseif BORDER_ONLY[key] then
                Style.PaintShellColors(s)
            elseif SHADOW_ONLY[key] then
                Style.PaintShadow(s)
            elseif GLOW_ONLY[key] then
                -- The lit border and the halo are both repainted by this.
                Style.PaintShellColors(s)
            elseif s.alwaysLayout or visible(s) then
                Style.LayoutShell(s)
            else
                s.dirty = true
            end
        end
    end
end)

-- /dui debug reports what the client did with a frame's shell, for diagnosing
-- look problems in game. Defaults to the player frame.
DUI.RegisterCommand("debug", function(rest)
    local name = (rest and rest ~= "") and rest or "DaylightUIFrame_player"
    local frame = _G[name]
    local s = frame and shellOf[frame]
    if not s then DUI.Print("debug: no shell on " .. name); return end
    local g = general()
    local probe = UIParent:CreateTexture()
    for _, file in ipairs({ CORNER, FILLET, SHADOW, Style.BAR.fill }) do
        DUI.Print(string.format("load %s = %s", file:match("[^\\]+$"), tostring(probe:SetTexture(file))))
    end
    probe:Hide()
    DUI.Print(string.format("borderPx=%s cornerPx=%s unit=%.4f eff=%.4f",
        tostring(g.borderPx), tostring(g.cornerPx), DUI.Pixel.Unit(s), s:GetEffectiveScale()))
    local c, f = s.border.TOPLEFT, s.fillet.TOPLEFT
    DUI.Print(string.format("corner shown=%s size=%.2fx%.2f tex=%s",
        tostring(c:IsShown()), c:GetWidth(), c:GetHeight(), tostring(c:GetTexture())))
    DUI.Print(string.format("fillet shown=%s visible=%s size=%.2fx%.2f tex=%s alpha=%.2f",
        tostring(f:IsShown()), tostring(f:IsVisible()), f:GetWidth(), f:GetHeight(), tostring(f:GetTexture()), f:GetAlpha()))
    DUI.Print(string.format("levels: frame=%d shell=%d over=%d (strata %s)",
        frame:GetFrameLevel(), s:GetFrameLevel(), s.over:GetFrameLevel(), s.over:GetFrameStrata()))
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:GetObjectType() == "StatusBar" then
            DUI.Print(string.format("  bar level=%d", child:GetFrameLevel()))
        end
    end
end, function() return DUI.L["/dui debug [frame] - report how a frame's border was drawn"] end)
