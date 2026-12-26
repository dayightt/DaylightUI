# Daylight UI for addon authors

Daylight UI has a public API, `DaylightUI.API`, for addons that want to look like Daylight UI or
build on its frames: add healer features to the raid tiles, put a marker on nameplates, dress your
own window in the same shells, fonts and colors, or give your settings a section of their own in
Daylight UI's options window.

Matching Daylight UI's look is a choice, never a rule. A plugin can just as well give Daylight UI a
look of its own, from one bar's fill up to every frame: see [Your own look](#your-own-look).

Build on what's on this page: it keeps working from update to update. When nothing here does what
you need, you may use Daylight UI's own functions and tables too
([Daylight UI's internals](#daylight-uis-internals)), knowing those can change in any update. You
(or your AI) may read any of Daylight UI's files to see how it works and what to call or hook, but
never copy its code, art or text into your addon: write your own.

Having an AI write the code? Read the next section first. The rest of the page is the full list
of calls.

## Using an AI to write it

AI tools often write WoW code for the wrong version of the game (old Classic rules) or make up
calls that don't exist. Paste this at the start of your chat so it writes code that works:

```
I'm writing a World of Warcraft addon for WoW: Forever (Interface 16001) and/or retail (Interface
120107): ask me which if I haven't said. Both run on the modern client (Midnight 12.x rules):
secret values in combat and under addon restrictions, C_* namespaces.
It builds on the Daylight UI addon, through DaylightUI.API. Rules:
- Use the calls in Daylight UI's API.md (I'll paste it) first. When none does what I want, you may
  use Daylight UI's own functions and tables (DaylightUI.Style, DaylightUI:GetModule(name).ns...),
  but tell me each one you used: they aren't promised and can change in any update. Never invent a
  call that isn't in API.md or in Daylight UI's files.
- You may read any of Daylight UI's files (the DaylightUI folder and every DaylightUI_ module
  folder) to understand how it works and find the function to Paint over, call or hook. Never copy
  its code, art or text into my addon: write the code yourself, in your own words.
- If I want my addon to match Daylight UI's look: make windows and controls with API.Skin,
  API.Text, API.Button, API.Close, API.Switch, API.Input, API.Bar and API.Menu; text colors from
  API.Colors() (VALUE, TEXT, LABEL, OFF, GOOD, WARN, BAD) or API.Accent(); text sizes "tiny",
  "small", "body", "head", "title". If I want a look of my own, draw it my way: that's allowed.
- To restyle Daylight UI's frames use me.Paint(kind, fn, { owns = {...} }) and the parts it hands
  over; to add things, draw on API.Attach(frame); to change the look everywhere, me.Wrap Daylight
  UI's Style functions. Don't move, resize, show or hide Daylight UI's frames themselves: its movers
  place them, its fade owns their alpha, and many are protected in combat.
- Health, threat and other combat values can be secret: never compare them, do math on them or use
  them in an if. Check with issecretvalue(x).
- Never use hooksecurefunc on Daylight UI's frames or the game's frames' methods. To change one of
  Daylight UI's own functions use me.Hook / me.Wrap.
```

Then paste this whole page (API.md) and say what you want to make. When the AI gives you code, run
it in game, and if anything breaks, paste the full error back to it (see "When something goes
wrong" below).

## The promise

```lua
local API = DaylightUI.API
print(API.major, API.minor)   -- 1, 32
```

- `minor` goes up when something is added. Old calls keep working.
- `major` goes up only when something promised here changes or goes away.
- Register as a plugin with the version you use: `needs = { 1, 33 }` for a picture per spec in your class icons (`specs` in `me.AddClassIcons`, 1.33), `{ 1, 32 }` for bar animations of your own (`me.AddBarMotion`), `API.Pop`, `API.SlideIn` and `me.Tween` (1.32), `{ 1, 31 }` for the auction, mail, quest item and recipe result frames (`"auctionrow"`, `"mailrow"`, `"mailitem"`, `"senditem"`, `"questitem"`, `"craftresult"`) and `lines.Chip`, `{ 1, 29 }` for a whole look on party and raid frames (the `shell`, `lineShell`, `percent`, `nameFont` and `percentFont` claims, `FrameThreat`, `API.FrameState`, `API.FrameReach`, a frame style's `rowAlways`, `rowNumber`, `frames` and `lineEnds`, the `separatorPx` setting, 1.29), `{ 1, 28 }` for icon rows (`API.IconRows`, `API.Icons`, `me.HideIcon`, `me.MoveIcon`, `me.SetIcon`, 1.28) and class icons (`me.AddClassIcons`, 1.28), `{ 1, 27 }` for NPC portraits (`me.AddNpcPortraits`, 1.27), `{ 1, 26 }` for a chat drawn whole (`StandIn("chat")`, `API.ChatLines`, the tab calls, `API.ChatAction`, `me.ChatInput`, `me.ChatMenuButton`, `API.ChatChannel`), `me.OwnFonts`, Daylight UI's settings in your own window (`API.SettingRows`, `API.SettingInfo`, `API.GetDefault`, `API.IsDefault`, `me.SetSetting`, `me.ResetSetting`), each meter window's `path` and `SettingChanged`'s source (1.26), `{ 1, 25 }` for the meter and threat stand-ins, the meter's fights, windows, reports and breakdown data, `me.ClickCast`, `me.AuraRow` and your movers' size, reset and save (1.25), `{ 1, 24 }` for more stand-ins (raid, buffs, debuffs, the XP bar, the target's cast bar, combat text), `me.HideGameFrame`, `me.InstallerSeen` and `API.OpenImport` (1.24), `{ 1, 23 }` for stand-ins, chat tabs, the campfire, batch overrides, `me.Get`/`me.Set`, packs and bar animations (1.23), `{ 1, 22 }` for quest title slots, a mover's settings button, custom rows and page samples (1.22), `{ 1, 21 }` for themes (1.21), `{ 1, 20 }` for shell styles, window motions, accents and sound sets (1.20), `{ 1, 19 }` for Paint on Daylight UI's windows, the game's skinned windows, aura icons, chat, the info panel, data texts, the XP bar and combat text (1.19), `{ 1, 18 }` for the window kit's pieces and the Auction House's `Shown`, `Last` and `Request` (1.18), `{ 1, 17 }` for missing buffs and XP orbs (1.17), `{ 1, 16 }` for Proc Alerts (1.16), `{ 1, 15 }` for the Auction House prices (1.15), `{ 1, 14 }` for the Cooldown Manager's state and watchers (1.14), `{ 1, 13 }` for the loot roll cards (1.13), `{ 1, 12 }` for the rich tooltip pieces (1.12), `{ 1, 11 }` for quest menu rows (1.11), `{ 1, 10 }` for your own setup guide (1.10), `{ 1, 9 }` for glow styles (1.9), `{ 1, 8 }` for frame styles (1.8), `{ 1, 4 }` for Paint on nameplates and
  their cast bars (1.4), `{ 1, 3 }` for Paint, hooks, texts and settings (1.3), `{ 1, 2 }` for the vendor's tiles, the profession window and font rows (1.2),
  `{ 1, 1 }` for the rest. If the player's Daylight UI is too old, or a different major, your plugin
  stays off with one line in chat instead of an error.

Add `## OptionalDeps: DaylightUI` (or `Dependencies`) to your `.toc` so Daylight UI loads first. A
plugin's Title ends in `(DaylightUI Plugin)` ([Naming](#a-plugin-of-your-own)).

## Quick start

```lua
local API = DaylightUI and DaylightUI.API
if not API or API.major ~= 1 then return end

local f = CreateFrame("Frame", "MyAddonWindow", UIParent)
f:SetSize(300, 200)
f:SetPoint("CENTER")
API.Skin(f, { window = true })            -- Daylight UI's window shell

local title = API.Text(f, "title")
title:SetPoint("TOPLEFT", 16, -14)
title:SetText("My Addon")

local close = API.Close(f, function() f:Hide() end)
close:SetPoint("TOPRIGHT", -10, -10)

local go = API.Button(f, "Go", 24)
go:SetSize(100, 24)
go:SetPoint("BOTTOM", 0, 16)
```

The player's font, accent color, text sizes and window opacity are read when you call these, so
your window matches whatever they've picked.

## Quick recipes

The jobs plugins do most, one short example each. The sections after this are the full list.

**Swap the cast bar's fill for your own texture** (it stays, cast after cast):

```lua
local me = DaylightUI.API.For("Neon")
me.Paint("castbar", function(bar, parts, cast)
    parts.fill:SetTexture("Interface\\AddOns\\Neon\\rainbow")
end, { owns = { "fill" } })
```

`owns` claims the fill: Daylight UI stops coloring and texturing it, so your texture shows as you
drew it. Without `owns` Daylight UI keeps its own look and your function paints on top after it.
The same function with `"platecast"` does the nameplates' cast bars (1.4).

**Recolor the nameplates' names** (1.4):

```lua
me.Paint("nameplate", function(plate, parts, unit)
    parts.name:SetTextColor(1, 0.85, 0.4)
end, { owns = { "name" } })
```

**Color action buttons your own way** (1.5), the job ElvUI plugins do on its bars:

```lua
me.Paint("actionbutton", function(button, parts, info)
    if not info or info.empty then return end
    if info.outOfRange then
        parts.icon:SetVertexColor(0.9, 0.2, 0.2)
    elseif info.noPower then
        parts.icon:SetVertexColor(0.3, 0.4, 1)
    else
        parts.icon:SetVertexColor(1, 1, 1)
    end
end, { owns = { "icon" } })
```

**Recolor every health bar** (unit frames, party and raid tiles):

```lua
for _, kind in ipairs({ "unit", "party", "raid" }) do
    me.Paint(kind, function(frame, parts, unit)
        parts.healthFill:SetVertexColor(0.2, 1, 0.8)
    end, { owns = { "healthFill" } })
end
```

**Add your own text to the unit frames** (players pick it in Extra text like Daylight UI's):

```lua
me.AddText("shards", { label = "Soul shards", on = { "power" },
    text = function(unit) return GetItemCount(6265) end })
```

**Mark something on a frame:**

```lua
me.Paint("bagslot", function(slot, parts, item)
    local mark = MyAddon:MarkFor(slot)                -- your own texture, made once on API.Attach(slot)
    mark:SetShown(item and item.itemID == 6265)
end)
```

**Give it a setting:** `me.AddOptionsGroup` (below) shows it in your own section of the options
window. Keep its value beside Daylight UI's own settings with `me.AddDefaults("UnitFrames", { neonGlow = 0.5 })`.

## Look like Daylight UI

| Call | What it gives you |
|---|---|
| `API.Skin(frame, opts)` | The shell: shadow, rounded border, band, bevel, background. Call it again after resizing. `opts`: `window = true` (background follows the player's window opacity), `noBorder`, `noBackground`, `noBevel`, `bgAlpha`, `borderPx`. |
| `API.Text(parent, size, justify)` | A font string in the player's font, outline and shadow. `size`: `"tiny"` `"small"` `"body"` `"head"` `"title"` (10/12/13/15/18). |
| `API.Bar(parent)` | A status bar with the Daylight gradient fill. Set it like any `StatusBar`. |
| `API.Button(parent, text, height)` | A button. Hovering traces its edge in the accent; click sound built in. |
| `API.MainButton(button, on)` (1.8) | Makes an `API.Button` your window's main action, like Daylight UI's Accept buttons: a lifted band, green text and lights moving round its edge in the glow style the player picked (they rest while the button is off, the player picked Off, or has motion off). `on = false` makes it plain again. One per window. |
| `API.GlowStyles()` (1.9) | The glow styles a player can pick, yours and other plugins' included: a list of `{ key, label }`, Daylight UI's five first (`circle`, `comet`, `breathe`, `twinkle`, `shine`). |
| `API.GlowAround(frame, on, opts)` (1.9) | Runs a glow style round any frame of yours. `opts`: `style` (a `GlowStyles` key; Circling when left out), `r, g, b` (one color, else the accent's two ends), `inset` (in from the edges, negative = outside), `thick` (a strip's width), `size` (a light's size). It eases in and out; the player's motion off keeps it away. `false` for something that isn't a frame. |
| `API.Close(parent, onClick, size)` | The close X. |
| `API.Switch(parent)` | An on/off switch. `sw.SetOn(true)`. |
| `API.Input(parent, opts)` | A text or search box. `opts`: `search`, `hint`, `numeric`, `onChange = function(text) end`. |
| `API.Menu(owner, keys, values, current, onPick, width, opts)` | A dropdown menu under `owner`. `keys` = the order, `values[key]` = the shown word, `onPick(key)`. `opts.atCursor = true` for a right-click menu. |
| `API.Tab(parent, text, opts)` (1.18) | A text tab: tan at rest, light on hover, the accent when picked, an underline that grows from the middle. `b.Pick(on)`, `b.SetOff(on)`, `b.FitWidth(pad, min)`. You size, place and set `OnClick`. |
| `API.TabLook(button, store, text, opts)` (1.18) | The same look on a button of your own: `text` is its font string, `store` a table to keep it on (`nil` = the button). You call `s.Paint(over)` on hover and `s.Pick(on, animate)`. `opts.under` puts the line right under the text. |
| `API.Link(parent, size, opts)` (1.18) | A text link: quiet text that turns the accent on hover as an underline grows. `b.SetLabel(text)` sizes it; set `OnClick`. |
| `API.Chip(parent, text)` (1.18) | A small rounded pill whose outline lights on hover and fills with the accent when picked: `b.SetOn(on)`, `b.FitWidth()`. |
| `API.Icon(parent, file, size, color, layer)` (1.18) | One of Daylight UI's icons (`file` names a picture in its `Media` folder, `"gear-small.png"`), tinted `color` (`{ r, g, b }`, tan when left out). |
| `API.IconButton(parent, file, tip, onClick, size, desc)` (1.18) | A bare icon as a button: tan at rest, the accent on hover, a small bump on a press, its name in a tooltip (`tip`: text or a function). `b.SetIcon(file)`, `b.SetOff(on)` (dimmed, the tooltip says why). |
| `API.Money(parent, opts)` (1.18) | An amount of money to type: gold, silver and copper boxes, each with its coin. `c.Copper()` reads it, `c.Set(copper)` fills it, `c.Focus()`; Tab steps through. `opts.onEnter`, `opts.onEscape`. |
| `API.ProgressBar(parent, height)` (1.18) | The rounded progress pill of Daylight UI's windows (a `StatusBar` from 0 to 1, in the player's bar texture). Color it with `API.BarAccent(bar, alpha)`. |
| `API.Scroll(scrollFrame, opts)` (1.18) | The thin scroll pill beside a list: shows while it overflows, full while scrolling or hovered, the wheel glides. `bar.Update()` after you refill. `opts`: `x` (gap), `step` (pixels per notch), `wheel = false` (you handle the wheel and call `bar.Wheel(delta)`), `read`/`write` for a list that isn't a ScrollFrame. |
| `API.Rule(parent, vertical)` (1.18) | A faint 1 px divider. You anchor it. |
| `API.Light(texture, on, instant)` (1.18) | Eases a row's hover highlight in or out. Make the texture yourself, faint white (`SetColorTexture(1, 1, 1, 0.06)`); `instant` skips the ease, for a refill. |
| `API.Grip(window, opts)` (1.18) | A resize grip in the bottom-right corner. `opts`: `min = { w, h }`, `set(w, h)` and `save(x, y)` to keep the size and spot, `resized(w, h, live)`, `reset()` (right-click). Not in a fight on a protected window. |
| `API.PaintAccent(texture, alpha, orientation)` (1.18) | Fills a texture with the accent: its gradient when the player picked one, else the one color. `"VERTICAL"` runs dark at the bottom to light at the top. `API.LINE` is how tall the accent line along a window's top is. |
| `API.CardColors()` (1.18) | The options window's surfaces, each `{ r, g, b, a }`: `window`, `sidebar`, `list`, `stage`, `card`, `cardEdge`, `cardLit`, `line`, `control`, `controlHover`, `track`. |
| `API.Caster(spec)` (1.18) | A secure cast button that sits over a row of your window, so a click on the row casts (windows can't hold secure buttons and still open in a fight). `spec`: `name` (a global name, required), `above()` (your window), `enter(row)`, `leave(row)`, `drag(row)`, `drop(row)`, `post(row, button)`. From a row's `OnEnter`: `c.Over(row, { type1 = "spell", spell = id })`; `c.Hide()` when the window closes. It hides when a fight starts; in a fight a click casts nothing. |
| `API.Accent()` | The player's accent color, `r, g, b`. Read it each time you paint; it can change. |
| `API.Colors()` | The text colors, each `{ r, g, b }`: `TITLE`, `VALUE`, `TEXT`, `LABEL`, `OFF`, `GOOD`, `WARN`, `BAD`, `DAMAGE`, `MONEY`. |
| `API.Font()` | The path of the player's font. |
| `API.FontFile(key)` | The path of the font a font row (below) saved: `"general"` or `nil` = the player's font. |
| `API.ClassColor(token)` | A class color, `r, g, b` (softened the way Daylight UI shows it). |
| `API.Fade(region, toAlpha, speed)` | Eases a region of yours to an alpha from where it is. `speed`: `"FAST"` `"NORMAL"` `"SLOW"` or seconds. A hidden region is only set to it, never shown. |
| `API.Pop(region, from, speed)` (1.32) | Grows a region of yours into place while it fades in. `from`: the share of its size it starts at (0.6 when left out). Ends at full alpha. |
| `API.SlideIn(region, dx, dy, speed, delay)` (1.32) | Glides a region of yours in from `dx`, `dy` pixels away while it fades in, after `delay` seconds (for rows arriving one after another). Ends at full alpha. |
| `me.Tween(key, from, to, speed, step, done)` (1.32) | Eases a number: `step(value)` runs each frame on the way, then `done()` once. `key` is a name or a frame, and is your addon's own; a new tween on it replaces the one running. `me` comes from `API.For`. |
| `API.Speed` | `{ FAST = 0.12, NORMAL = 0.2, SLOW = 0.4 }`, the only three speeds Daylight UI uses. |

To fit in, color text the way Daylight UI does: values `VALUE` (white), sentences `TEXT` (soft
white), labels `LABEL` (tan), unavailable things `OFF`. Use color only on the one or two words a
glance needs: a number that matters in the accent, `GOOD`/`WARN`/`BAD` for done, low and out. Avoid
plain gray.

## Your own look

All of the above is for plugins that want to blend in. A plugin with a look of its own is just as
welcome: its own textures, fonts, colors and shapes, on its own windows or over Daylight UI's
frames. From the smallest change to the biggest:

- **A whole look at once (1.21):** `me.AddTheme` ([Themes](#themes-121)): your accent, fonts,
  textures, borders, shell style, window motion and sounds, as one card players apply.
- **One piece of one kind of frame:** `me.Paint` with `owns` ([Paint](#paint-your-look-on-daylight-uis-frames)).
  Daylight UI stops coloring and texturing what you claim, and your function runs after each of its
  paints.
- **Pieces of your own on a frame:** draw them on `API.Attach(frame)`, in any look.
- **Everything else Daylight UI draws (1.19):** its windows, the game's windows it dresses, buff and
  debuff icons, the chat, the info panel and minimap, data texts, the XP bar and combat text are
  all `me.Paint` kinds too ([Paint](#paint-your-look-on-daylight-uis-frames)).
- **Unit frames shaped your way:** `me.AddFrameStyle` ([Frame styles](#frame-styles-18)), with your
  own heights and pieces.
- **Your own glow:** `me.AddGlowStyle` ([Glow styles](#glow-styles-19)).
- **Your own class icons (1.28), and one per spec (1.33):** `me.AddClassIcons` ([Class icons](#class-icons-128)).
- **Your own NPC pictures (1.27):** `me.AddNpcPortraits` ([NPC portraits](#npc-portraits-127)).
- **Every frame's border, corners and shadow (1.20):** `me.AddShellStyle`
  ([Shell styles](#shell-styles-120)), picked by players in General.
- **How windows open and close, the accent, the UI sounds (1.20):** `me.AddWindowMotion`,
  `me.AddAccent`, `me.AddSoundSet` ([below](#window-motions-120)).
- **How health, power and cast bars move (1.32):** `me.AddBarMotion`
  ([Bar animations](#bar-animations-of-your-own-132)).
- **Everything at once:** a shell style (above) covers every shell; when it can't do what you need,
  every shell (border, band, shadow, background) Daylight UI puts on a frame
  is laid out by `DaylightUI.Style.LayoutShell`, every text it makes comes from `Style.Text`, every
  button from `DaylightUI.Widgets.Button`. Wrap them and your look reaches every frame, including
  ones made later and every repaint after a settings change:

```lua
local me = DaylightUI.API.For("Brutal")
me.Wrap(DaylightUI.Style, "LayoutShell", function(original, shell, ...)
    original(shell, ...)              -- or skip it and draw the whole shell yourself
    Brutal:Dress(shell, shell:GetParent())
end)
```

Wrap at your file's load: Daylight UI loads first and builds most of its frames at login, after
you. Frames already on screen pick it up at the next repaint (`DaylightUI.NotifyStyleChanged()`
asks for one, run once the fight is over). These are Daylight UI's internals, not promised calls: read
[Daylight UI's internals](#daylight-uis-internals) for what that means.

## Build on Daylight UI's frames

### Find a frame

| Call | Returns |
|---|---|
| `API.GetUnitFrame(unit)` | The frame showing that unit: a shown raid tile first, then party, then the single frames (player, target, focus...), then party pets. `nil` if none. |
| `API.GetNameplate(unit)` | The nameplate for `"nameplate3"` and so on. |
| `API.FrameState(frame)` (1.29) | `"dead"`, `"ghost"`, `"offline"` or `nil` for a unit frame, party member or raid tile: what Daylight UI drew, so your paint can gray its body to match. A hunter feigning death is `nil`. Already right inside the paint a change causes. |
| `API.FrameReach(frame)` (1.29) | `up, down, left, right`: how far the frame's pieces can reach past it, in its own units. See [A frame's reach](#a-frames-reach-129). |
| `API.GetActionButton(bar, i)` | Button `i` of action bar `bar`: its number `1`-`8`, or its key `"main"`, `"bar2"`, `"left"`, `"right"`, `"bar5"`-`"bar8"`. |
| `API.GetActionBar(bar)` (1.5) | The frame holding a whole bar: the same numbers and keys, plus `"stance"`, `"pet"`, `"possess"` and `"totem"`. |
| `API.GetShopTile(tab, index)` | The vendor window's tile for an item: `tab` = `"buy"` or `"buyback"`, `index` = the game's index there. `nil` when it isn't on show. |
| `API.GetCraftRow(recipeID)` | The profession window's line for a recipe, while it's on show. |
| `API.GetQuestRow(questID)` | The quest tracker's row for a quest, while it's on show. |
| `API.GetRollCard(rollID)` (1.13) | The card showing a loot roll, by the game's roll id (the one `START_LOOT_ROLL` gives), while it's on show. |
| `API.AuctionItem(frame)` (1.31) | What an Auction House row shows: `page, itemKey, itemID, auctionID`. `page` is `"buy"` or `"mine"` (the My auctions tab), `itemKey` a copy of the game's item key, and `auctionID` is there on My auctions only. |
| `API.QuestItem(frame)` (1.31) | What a quest's item tile shows: `questID, type, index, link`. `type` is the game's word (`"required"`, `"choice"` or `"reward"`) and `index` its place among them. `link` is `nil` until the game has loaded the item, and for the sample talk. |
| `for frame, unit in API.Frames(kind) do ... end` | Every frame of one kind. |

Kinds: `"unit"` (player, target, targettarget, pet, focus, focustarget, pettarget), `"party"`, `"raid"`, `"partypet"`,
`"nameplate"`, `"actionbutton"`, and since 1.2 the rows of Daylight UI's windows:

- `"shoptile"`: an item tile in the vendor window. Its `unit` is `"buy:<index>"` (the shop) or
  `"buyback:<index>"` (Buy back). `API.ShopItem(frame)` returns `tab, index, itemID, link`.
- `"craftrow"`: a recipe line in the profession window. Its `unit` is the recipe's id.

Since 1.3:

- `"castbar"`: a cast bar (yours, your target's, your focus's, each party member's). Its `unit` is
  the unit it shows.
- `"questrow"`: a quest in the quest tracker. Its `unit` is the quest's id.
- `"bagslot"`: an item slot in the bag, bank and alts windows. Its `unit` is `"bag:slot"`; a saved
  copy (an alt's bags) comes as a preview.

Since 1.4:

- `"platecast"`: a nameplate's cast bar. It comes and goes with its plate, and its `unit` is the
  plate's (`"nameplate3"`). Same pieces and `info` as `"castbar"`, so one function can paint both.

Since 1.13:

- `"rollcard"`: a loot roll's card, one per roll on show (Need, Greed, the time left and the group's
  picks and rolls). Its `unit` is the game's roll id. Cards are reused: `FrameUnitChanged` when one
  shows the next roll, `FrameRemoved` when its roll leaves. Each change to the roll (a pick, a roll,
  the winner) paints it again and sends `FrameStyled`. The two sample cards on the Loot rolls options
  page come as previews. There are no cards while the player uses the game's own roll popups (the
  Loot rolls switch, or the controller UI).

Since 1.17:

- `"buffreminder"`: an icon in the missing-buffs row above the character. Its `unit` is the buff's
  key: `"fortitude"`, `"wild"`, `"intellect"`, `"spirit"`, `"shadow"`, `"shout"`, a blessing
  (`"might"`, `"wisdom"`, `"kings"`, `"salvation"`, `"light"`, `"sanctuary"`), the class buff
  (`"innerfire"`, `"armor"`, `"aura"`, `"aspect"`, `"shield"`, `"demonarmor"`), `"weapon:main"`,
  `"weapon:off"`, `"food"`, `"camp"`, `"sleepingBag"`, `"scroll:<stat>"`, or a plugin's
  `"<plugin>:<key>"`. Icons are reused: `FrameUnitChanged` when one shows another buff,
  `FrameRemoved` when its buff stops missing. Test mode and the options' preview icons come as
  previews.

Since 1.19, for painting (no `unit`; `FrameMade` tells you about each one as it's made):

- `"window"`: each of Daylight UI's windows (spellbook, character, bags, NPC, mail, group finder,
  the Ask box...).
- `"gamewindow"`: each of the game's windows the Skins module dresses (friends, guild, the map...).
- `"aura"`: a buff or debuff icon: the buff bars', the unit frames' and the raid tiles'.
- `"chat"`: the chat, one frame (its holder).
- `"infopanel"`: the info panel with its minimap and the data bar, one frame (its holder).
- `"datatext"`: one data text slot, in the panel, the data bar or a plugin's panel.
- `"xpbar"`: the XP bar, and the separate reputation bar.
- `"combattext"`: one scrolling combat text line (lines are reused), and the low health and low
  mana warnings.

Since 1.5:

- `"actionbar"`: a bar's holder, the frame its buttons sit in. Its `unit` is the bar's key
  (`"main"`, `"bar2"`... `"stance"`, `"pet"`). It gets `FrameStyled` each time the bar is laid out
  again (size, rows, spacing). An `"actionbutton"`'s `unit` is `"<bar number>:<button>"`, `"1:5"`.

Tiles and lines are reused as the list changes (a search, another vendor), so they work like
nameplates: `FrameUnitChanged` when one shows another item, `FrameRemoved` when it's hidden or the
window closes. After every fill (money or bags changed, a search, a skill-up) each one on show gets
`FrameStyled`: that's your cue to repaint, since Daylight UI just painted it again. A tile that keeps
its index but holds another vendor's item gets `FrameUnitChanged` with the same `unit`: read
`API.ShopItem` again. These windows can be switched off (or replaced by DaylightMogul's); then there
are no tiles or lines at all, except at the vendor: DaylightMogul's vendor window hands its tiles over
as `"shoptile"` frames the same way, and `me.FilterShop` works on its shelf too.

#### Items at the Auction House, in the mail, on quests and recipes (1.31)

These work like the vendor's tiles: reused as the list changes, `FrameStyled` after each fill,
`FrameRemoved` when one is hidden, the window closes, or it shows something with no item.
`API.GetPart(frame, "icon")` and `"name"`, `API.Attach` and [Paint](#paint-your-look-on-daylight-uis-frames)
work on all of them. Nothing is worked out until an addon asks for frames (a frame event, `me.Paint`
or `API.Frames`), and the first one to ask is told what's on show already.

| Kind | What it is | `unit` |
|---|---|---|
| `"auctionrow"` | a row on the Auction House's Buy and My auctions tabs | `"buy:<price key>"`, or `"mine:<auction ID>"` (your own auctions and the ones you bid on). Ask `API.AuctionItem(frame)` for the item. The price steps and reasons under a picked row aren't frames |
| `"mailrow"` | a letter in the inbox list that holds an item | the letter's index, as `GetInboxHeaderInfo` takes it |
| `"mailitem"` | an item in the open letter | `"<letter>:<attachment>"`, the two numbers `GetInboxItemLink` takes |
| `"senditem"` | an item on the Send tab | the send slot, as `GetSendMailItem` takes it |
| `"questitem"` | an item a quest asks for, gives or lets you choose, in the NPC window and the quest log (which lists no asked-for items) | `"<quest ID>:<type>:<index>"`. Ask `API.QuestItem(frame)`. Spells and currencies aren't frames |
| `"craftresult"` | the line of the item the picked recipe makes, in the profession window | the recipe's ID. An enchant that makes no item has none |

A letter's index moves when one above it is taken or deleted: each row gets `FrameUnitChanged` with
its new index, and also when another letter lands on the same index, so read the mail again on
every `FrameUnitChanged` and `FrameStyled`. The sample talk of the options window comes as a
preview.

Every one is a plain frame of Daylight UI's, never a secure one, so all of these calls, and drawing
on the holder, work in combat too. With a window switched off (the game's own in its place) its
kinds never come.

```lua
-- Mark quest rewards you haven't collected.
API.On("FrameStyled", function(kind, tile)
    if kind ~= "questitem" then return end
    local questID, what, index, link = API.QuestItem(tile)
    MyAddon:ShowMark(API.Attach(tile), what ~= "required" and link and MyAddon:Missing(link))
end, "MyAddon")
```

### Hear when they change

```lua
local handle = API.On("FrameMade", function(kind, frame, unit, isPreview)
    if kind == "raid" then MyAddon:Decorate(frame) end
end, "MyAddon")
-- API.Off(handle) stops it.
```

| Event | Arguments | When |
|---|---|---|
| `FrameMade` | kind, frame, unit, isPreview | A frame is made. A listener added later is told about every frame already made, so you never miss one. |
| `FrameUnitChanged` | kind, frame, unit, isPreview | A frame shows a different unit (a raid tile after a roster change, a reused nameplate, a new target). |
| `FrameRemoved` | kind, frame, unit, isPreview | A frame lets its unit go. A reused frame gets this for the old unit before `FrameUnitChanged`. |
| `FrameStyled` | kind, frame, unit, isPreview | Daylight UI repainted the frame (settings changed). Redo your own look here. |
| `FrameThreat` (1.29) | kind, frame, unit, level | Threat on a unit frame, party member or raid tile changed: `level` is `"aggro"`, `"warn"` (your own frames, in a group, close to pulling) or `nil`. Once per change, test mode's samples included, and a listener added mid-fight is told who has it now. It follows the frame's own Show threat switch, so you draw what Daylight UI would. Never a secret. |
| `StyleChanged` | | The player changed the font, accent or another look setting. |
| `SettingChanged` | scope, path, value, source | Any Daylight UI setting changed. Since 1.26, `source` says who changed it: `"player"` (a row of the options window), `"plugin:<name>"` (`me.SetSetting`, `me.ResetSetting`, `me.Set`), `"hold"` (a plugin's `me.Override` or stand-in taking it, or giving it back), or `nil` (Daylight UI itself: the setup guide, a profile, a custom row). Skip your own echo with `source == "plugin:MyAddon"`. `value` is the saved value. |
| `TestModeChanged` | | `/dui test` turned on or off. |
| `UnlockChanged` | | `/dui unlock` or lock. |
| `Login` | | Daylight UI finished loading for this character. |
| `CraftShown`, `CraftHidden`, ... | | The profession window's own: see "The profession window" below. |

`isPreview` is true for sample frames (test mode, the options window's live preview). Lookups never
return those, but events include them so your additions show in the preview too.

Pass your addon's name as the third argument: if your handler errors, chat names your addon once,
and Daylight UI and the other handlers keep running.

### Put your pieces on a frame

```lua
API.On("FrameMade", function(kind, frame)
    if kind ~= "raid" and kind ~= "party" then return end
    local holder = API.Attach(frame)
    local mark = holder:CreateTexture(nil, "OVERLAY")
    mark:SetSize(10, 10)
    mark:SetPoint("TOPRIGHT", -2, -2)
    mark:SetColorTexture(API.Accent())
end, "MyAddon")
```

`API.Attach(frame)` gives you a plain frame laid over Daylight UI's frame, above its art. It's the
same holder every time you ask. Draw your own pieces on that rather than on Daylight UI's: its
parts can change between versions (to restyle the parts themselves, use
[Paint](#paint-your-look-on-daylight-uis-frames)). Only Daylight UI's frames (the ones the frame events and lookups hand you) get a
holder; any other frame gets `nil`.

To tint a tile's or a line's own pieces, ask for them by name: `API.GetPart(frame, part)`, `part` =
`"icon"` (a texture) or `"name"` (a font string), on `"shoptile"` and `"craftrow"` frames and the 1.31 item
frames. Paint
them in `FrameStyled`; Daylight UI repaints them on every fill.

```lua
-- Mark demon grimoires you already know at the vendor.
API.On("FrameStyled", function(kind, tile)
    if kind ~= "shoptile" then return end
    local tab, index, itemID = API.ShopItem(tile)
    if tab == "buy" and itemID and MyAddon:Known(itemID) then
        API.GetPart(tile, "icon"):SetVertexColor(0.4, 0.4, 0.4)
        API.GetPart(tile, "name"):SetTextColor(unpack(API.Colors().OFF))
    end
end, "MyAddon")
```

### The profession window

| Call | What it does |
|---|---|
| `API.SelectCraftRecipe(recipeID)` | Picks a recipe, as a click on its line would: it lights, scrolls into view and shows on the right. `true` when it did; `false` when the window isn't open on your own profession or the recipe isn't learned. |
| `API.GetCraftProfession()` | The open profession: `skillLine, name`. `nil` while the window is shut. |
| `me.AttachCraftPane(width)` | A panel of yours docked to the window's right edge (below). |

Its events (`API.On`, like the frame events):

| Event | Arguments | When |
|---|---|---|
| `CraftShown` | | The profession window opened. |
| `CraftHidden` | | It closed. |
| `CraftProfessionChanged` | skillLine | It shows a profession (on opening too, after `CraftShown`). |
| `CraftRecipeSelected` | recipeID | A recipe is picked: a click, `API.SelectCraftRecipe`, or the first one when a profession opens. |
| `CraftStarted` | recipeID, count | Create or Create all started making `count`. |
| `CraftMade` | recipeID, done, count | One more made. |
| `CraftStopped` | recipeID, done, count | Making ended: all made, stopped, or a cast failed (`done` < `count`). |

These are Daylight UI's own profession window only. With it switched off, or DaylightMogul's in its
place, they never come; listen to the game's `TRADE_SKILL_SHOW` and `TRADE_SKILL_CLOSE` too if you
want both.

```lua
local me = API.For("MyAddon")
local pane = me.AttachCraftPane(220)      -- the same frame each time you ask
local title = API.Text(pane, "head")
title:SetPoint("TOPLEFT", 14, -14)
me.On("CraftRecipeSelected", function(recipeID)
    title:SetText(C_TradeSkillUI.GetRecipeInfo(recipeID).name)
end)
```

The pane sits on the window's right edge, the window's full height, in the window's own shell. It
moves, scales, opens and closes with the window, and the game's other windows make room for it. Two
plugins' panes sit side by side, in the order they asked. Asking again with another width resizes
yours. It never shows while Daylight UI's profession window isn't in use.

### Paint: your look on Daylight UI's frames

```lua
local handle = me.Paint(kind, function(frame, parts, info) ... end, { owns = { "fill" } })
API.Off(handle)   -- stop: the frames get Daylight UI's look back at once
```

Your function runs on every frame of that kind there now (a frame made later, as it's made), then
again right after each time Daylight UI paints one. That's the whole job: no events to listen to,
nothing to find. `parts` are the frame's pieces by name; `info` says what it shows (below), and can
be `nil` on the first call. Your errors name your addon; Daylight UI's own paint has already
happened, and your function is called again on the next one.

`owns` claims pieces: Daylight UI stops coloring and texturing them (sizes, places and shapes
stay its own). Two plugins claiming the same piece: the first keeps it, the second gets one line in
chat. When you stop, the piece passes to the next plugin that asked for it, or back to Daylight UI.

| Kind | Parts | When it's painted | `info` |
|---|---|---|---|
| `"castbar"` | `fill`, `bar`, `back`, `name`, `time`, `icon` | each cast or channel, an interrupt, a setting | `{ unit, spellID, channel, notInterruptible, interrupted }` |
| `"platecast"` (1.4) | the same as `"castbar"` | each cast or channel, an interrupt, a setting | the same as `"castbar"` |
| `"meterrow"` (1.6) | `bar`, `fill`, `back`, `name`, `amount`, `rank`, `icon` | someone else in the row, a class or mode change, a setting | a `API.MeterRows` entry |
| `"actionbutton"` (1.5) | `icon`, `border`, `band` (tables of textures), `hotkey`, `count`, `macro` (the macro's name), `cooldown`, `highlight`, `pushed`, `checked`, `flash` | a new action in the slot, a change in how it reads (usable, short of power, out of range, a real cooldown starting or ending, a proc, hover or press lighting the border), a setting; never on a cooldown tick | `API.ButtonInfo`'s table (below) |
| `"nameplate"` (1.4) | `health`, `healthFill`, `healthBack`, `healthText`, `power`, `powerFill`, `powerBack`, `name`, `guild` (the guild or title line), `level`, `dragon` (the elite mark), `marker` (the raid marker), `cast` (its cast bar's frame); 1.23: `quest` (the quest mark's text), `questArt` (its objective icon's frame, the texture is `.icon`), `questCount` (the 4/10 beside it) | a new unit, a recolor (reaction, threat, tapped, a boss or rare color), the level, guild line or power type, a setting; never on each health tick | the unit |
| `"unit"`, `"party"`, `"raid"`, `"partypet"` | `health`, `healthFill`, `healthBack`, `power`, `powerFill`, `powerBack`, `name`, `level`, `texts` (a list), `portrait`, `classIcon`, `ring` (the portrait's ring), `dragon` (an elite's dragon around it), `model` (the 3D portrait), `crest` (the elite badge on frames with no portrait), `badges` (the status icons by name: `leader`, `rest`, `pvp`, `level`...), `border`, `band` (lists of textures); 1.8: `style` (the frame style it wears: `"daylight"`, `"ribbon"` or a plugin's `"MyPlugin:key"`), `row` (the name row above the bar, in a style with one), `line` (the power line under it); 1.29: `percent` (the health text), `shell` (the frame's whole border, band, shadow and background), `lineShell` (the power line's) | a new unit, a recolor (class, reaction, dead, offline), a layout or setting; never on each health tick | the unit |
| `"questrow"` | `title`, `objectives` (a list), `bar`, `icon` | each layout of the tracker | `{ questID }` |
| `"bagslot"` | `icon`, `count`, `border` (a list of textures) | each fill of the slot | `{ bag, slot, itemID, link, quality, count }` |
| `"shoptile"` | `icon`, `name` | each fill of the shelf | `{ tab, index, id, link }` |
| `"craftrow"` | `icon`, `name` | each fill of the list | `{ recipeID }` |
| `"auctionrow"` (1.31) | `icon`, `name` | each fill of the row: a search, a sort, a scroll, a new price | `{ page, itemKey, id, auctionID }` |
| `"mailrow"` (1.31) | `icon`, `name` | each fill of the inbox list | `{ letter }` |
| `"mailitem"` (1.31) | `icon`, `name` | each fill of the open letter | `{ letter, slot, id }` |
| `"senditem"` (1.31) | `icon`, `name` | each fill of the Send tab's items | `{ slot, id }` |
| `"questitem"` (1.31) | `icon`, `name` | each fill of the quest page | `{ questID, type, index, id, link }` |
| `"craftresult"` (1.31) | `icon`, `name` | each fill of the recipe page, not a change of its count alone | `{ recipeID, id }` |
| `"tooltip"` (1.12) | `panel`, `light`, `banner`, `icon`, `title`, `bar`; 1.13: `dps` (a weapon's big damage per second line) | each layout of the Rich card ([Tooltips](#tooltips-17-112)) | `{ kind, style, unit, link, spellID }` |
| `"rollcard"` (1.13) | `card`, `line` (the quality line along its top), `icon`, `name`, `sub`, `summary` (the line saying where the roll stands), `bar` and `time` (the time left), `buttons` (by pick: `need`, `greed`, `transmog`, `disenchant`, `pass`), `rows` (a line per pick anyone made, Need first, Pass last: each `{ frame, name, pick, kind }`; `name` is the line's text, the names with their rolls, `pick` its icon, `kind` the pick) | a new roll on the card, each pick, roll and winner, the time running low | `{ rollID, link, itemID, quality, done, mine (your pick), winner (a name), timeLow, sample, players = { { name, class, pick, roll, self, winner }, ... } }` |

| `"window"` (1.19) | `shell`, `topLine` (the accent line along the top), `rule` (the line under the header), `title`, `sub`, `close`, `portrait`, `portraitRim`, `tabs` (a list), `bankTabs` (the bank's), `headerRight` (the icon left of the close X), `grip` | made, a new title, each style change, the window's own settings | `{ name }`: the window's global name (`"DaylightUIAsk"`, `"DaylightUIBags"`...) |
| `"gamewindow"` (1.19) | `shell`, `topLine`, `title`, `close` | dressed, each time it shows, each style change | `{ name }`: the game frame's name |
| `"aura"` (1.19) | buff bars: `icon`, `edge`, `edgeR` (the edge's two halves), `caps` (its corners by `TOPLEFT`...), `shade`, `duration`, `count`, `cooldown`, `badge`; unit frames and raid tiles: `icon`, `shade`, `duration`, `count`, `cooldown`, `edge` (a debuff's), `border` (a buff's outline shell), `halo` | made, each restyle (a setting, a style change), the weapon slots on each enchant change | buff bars: `{ bar, group, helpful, weapon, popout }` (`bar` is `"buffs"` or `"debuffs"`); unit frames: `{ frame, helpful, tile }` |
| `"chat"` (1.19) | `panel` (the corner panel's shell), `area`, `rule`, `tabRow`, `labels` (the tab labels), `floats` (undocked windows' shells), `inputs` (the edit boxes' backdrop shells), `side` (the second panel's shell), `box`, `boxTopLine`, `boxTabs`, `sideTabs` (the Daylight chat box's) | each refresh (a setting, a style change), the edit box changing channel | `{ style }`: `"daylight"` or `"classic"` |
| `"infopanel"` (1.19) | `body`, `xpBox`, `meterBox`, `dataBox`, `meterWindow` (shells), `arrow` (the fold tab), `ring` and `north` (a round map's ring), `buttons` (`calendar`, `tracking`, `mail`, each `{ case, glyph }`), `location`, `clock`, `fps`, `coords`, `dataBar` (`{ body, line, light, tab }`) | each refresh (a setting, a style change), the map re-fit, a claimed minimap button lighting or going quiet | `nil`, or `{ button, lit, alert }` for a claimed minimap button |
| `"datatext"` (1.19) | `text`, `icon` | each time its text changes (never on a poll that changes nothing), a new layout | `{ key, ink }`: the text's key (`"gold"`, `"fps"`...) and `ink()`, the color Daylight UI would draw its number in |
| `"xpbar"` (1.19) | the XP bar: `bar`, `fill`, `rested`, `banked`, `text`, `restedSpan`, `shimmer`, `ticks`, `repBar`, `repShine`, `shell`; the reputation bar: `bar`, `fill`, `text`, `shine`, `shell` | each XP or reputation change, a setting, a style change | `{ which, rep, color }`: `which` is `"xp"`, `"rep"` (the XP bar showing a reputation) or `"repbar"`, `rep` the standing, `color` Daylight UI's |
| `"combattext"` (1.19) | `text`, `tick`, `rule`, `flare`; a warning has `text` only | each line shown, its spell school's color arriving a moment later, a setting | `{ kind, crit, stream, school, warning }` (no amount: it's secret) |

Loot roll cards: claims honored are `line` and `name` (the item's quality color) and `bar` (the
time left: Daylight UI's accent, and its warning color near the end; `info.timeLow` says which). The
buttons press the game's own roll, so leave their clicks alone.

Action buttons: claims honored are `icon` (Daylight UI stops tinting, fading and graying it),
`border` (the border and band stop changing color: read `info.border` to light it yourself),
`hotkey`, `count` and `macro` (their text color). Only bars 1-8 are buttons of Daylight UI's; the
stance and pet buttons are the game's.

Windows (1.19): claims honored are `topLine`, `rule`, `portraitRim`, `tabs`, `grip` and `title` (its
color). The shell is laid out again by Daylight UI on every style change, then your function runs:
paint it there. Game windows: `topLine` and `title`. Their parts are only what Daylight UI added or
restyled, so leave the game's own frame alone (writing to it can break the game's code).

Aura icons (1.19): the game makes these buttons and locks them in a fight, a boss encounter, a
keystone and a PvP match, even between pulls. Your function is never called while they're locked:
those paints wait and run once it lifts, so a painter started mid-fight paints after it. Claims
honored are `edge` on the buff bars' buffs and `border` on the unit frames' buffs. A debuff's edge
is its dispel color, drawn by the game: fight information, so it stays Daylight UI's. There's no
`info` about the aura itself (the game hides it in a fight).

Chat (1.19): claims honored are `panel` (every chat panel's border color), `inputs` (the edit boxes'
borders, which take the channel's color) and `boxTopLine`. Only Daylight UI's own pieces are parts:
the game's chat windows, tabs and edit boxes feed its secure code, so leave them alone.

Info panel (1.19): claims honored are `ring` (with `north`), `buttons`, `clock`, `fps` and `coords`.
A claimed minimap button is never lit by Daylight UI: your function is called with `{ button, lit,
alert }` when it should light or go quiet.

Data texts (1.19): a claimed `text` is drawn with no color codes, so your `SetTextColor` shows;
`info.ink()` gives the color Daylight UI would have used.

XP bar (1.19): a claimed `fill` leaves both the fill and the rested part to you.

Combat text (1.19): claims honored are `text`, `tick`, `flare` and `rule`, the school's color
included. Lines come fast in a fight: keep your function short.

Pieces a unit frame doesn't have (a raid tile's portrait) are `nil`. Claims that are honored on
every repaint, the per-tick health color too: `healthFill`, `healthBack`, `powerFill`, `powerBack`,
`name`, `percent` (1.29), `ring` and `dragon` on unit frames, `fill` and `back` on cast bars (a nameplate's too), and on nameplates
`healthFill`, `healthBack`, `powerFill`, `powerBack`, `name`, `guild`, `level` and `dragon`. A
`back` claim counts together with its fill's. A nameplate's threat border, glow and pulse stay
Daylight UI's over a claimed fill (they're fight information). The same goes for a portrait's red threat band and pulse over a claimed ring. Other pieces are painted only at the moments
in the table, so your paint right after wins. A cast you can't interrupt still shows Daylight UI's
warning over a claimed fill (it's fight information), and `interrupted` says the bar is showing an
interrupt. In a fight, another unit's `notInterruptible` and `spellID` may be secrets: hand them to
setters that take them (a `...FromBoolean` setter, `SetText`), never compare or test them. A plugin that wants to follow health uses the game's events
like any addon. `API.Parts(frame)` gives any frame's parts; `API.GetPart(frame, name)` one.

Your whole look on a unit frame, party member or raid tile (1.29):

- `shell` and `lineShell`: Daylight UI hides that whole shell (border, band, shadow, background,
  corner caps and glow) and keeps it hidden through every layout, threat change and style change,
  for a tile made mid-fight too. The frame keeps its border size, so the bars sit where they did
  and the dispel border highlight keeps its thickness. Draw your own rim, well and shadow in your
  paint. The red threat border went with the shell: draw yours from `FrameThreat`.
- `percent`: the health text keeps your color, on a dead, ghost or offline unit too.
- `nameFont` and `percentFont`: the text keeps the font, size and outline you `SetFont`, through
  layouts and the player's font settings. Daylight UI still places it, shows or hides it and writes
  it. Claiming `name` alone is as before: your color, Daylight UI's font.

```lua
me.Paint("party", function(frame, parts)
    parts.name:SetFont(MY_FONT, 12, "")
    parts.percent:SetFont(MY_FONT, 11, "")
    MyRim(frame, API.FrameState(frame))
end, { owns = { "healthFill", "healthBack", "shell", "lineShell", "nameFont", "percentFont" } })
me.On("FrameThreat", function(kind, frame, unit, level)
    if kind == "party" or kind == "raid" then MyAggro(frame, level == "aggro") end
end)
```

#### A frame's reach (1.29)

`API.FrameReach(frame)` returns `up, down, left, right`: how far everything the settings can put
around a party member or raid tile reaches past it, in the frame's own units. It counts every row
an aura group's count can fill, outside icons, the name tab or row and the power line, the portrait
ring, and a party pet, party target or cast bar of its own that is switched on. It is worked out
from the settings, never from what shows now, so it is the same with no auras, mid-cast and in a
fight. For a single unit frame (player, target...) it is the name tab or row, the power line and
the portrait ring only: aura rows, hung cast bars and swing timers are not counted there. `nil`
for anything else.

```lua
-- Party spacing that never lets one member's pieces touch the next.
local function Space()
    if InCombatLockdown() then return end
    local f = API.GetUnitFrame("party1")
    local up, down = API.FrameReach(f)
    if up then held = me.Override("UnitFrames", "party.spacing", math.ceil(up + down) + 10) end
end
```


### Action bars

| Call | What it does |
|---|---|
| `API.ButtonInfo(button)` (1.5) | What a button shows and how it reads now, the same table its paint gets: `bar` (1-8), `barKey`, `index`, `slot`, `type` and `id` (the game's `GetActionInfo`), `empty`, `usable`, `noPower`, `outOfRange`, `cooling` (a real cooldown, not the global one), `proc`, `checked` (being cast, queued or repeating), `border` (why its border is lit: `"proc"`, `"pressed"`, `"hover"`, `"form"`, `"active"`, or `nil`). `nil` for any other frame. |
| `API.BindKeys()` (1.5) | Opens the game's key binding mode on the bars, as the Bind keys button on Action bars › Button look does. `false` in a fight or with the bars switched off. |
| `API.Glow(frame, on, r, g, b)` (1.5) | The glow the Cooldown Manager uses (the game's proc ring, easing in and out) on any of Daylight UI's frames, in your color or the accent. It sits on the frame's `API.Attach` holder, so it never fights Daylight UI's own glows. `false` for another frame or with the bars off. |

```lua
-- Light a button while your addon's buff is missing.
local button = API.GetActionButton(1, 3)
API.Glow(button, MyAddon:BuffMissing(), 1, 0.8, 0.2)
```

Where ElvUI plugins hook `StyleButton` or LibActionButton's `OnButtonUpdate`, `OnButtonUsable` and
`OnButtonState`, use `Paint` on `"actionbutton"`: it runs at the same moments, with `info` saying
what changed. Bars are made when the game loads, so a plugin can't add bars of its own.

### Your own texts on the unit frames

```lua
me.AddText(key, { label = "Soul shards", on = { "power" }, events = { "UNIT_AURA" },
    text = function(unit, frame) return text, r, g, b end, sample = "3" })
```

Players pick it in a frame's Extra text, beside Daylight UI's own (saved as `"MyAddon:key"`).
`on` = which of the frame's own updates redraw it: `"health"`, `"power"`, `"identity"` (name,
class, level), `"flags"` (AFK, dead), `"roster"`. `events` = game events whose first argument is a
unit: the frames showing that unit redraw it. `text` may return a secret (it's passed to `SetText`
whole); the color is optional. `sample` shows on test mode and the options preview. A text whose
addon is gone shows nothing.

### Daylight UI's internals

When nothing on this page does what you need, use Daylight UI's own code: it's all yours to call,
read and hook. The core is the global `DaylightUI` (`DaylightUI.Style`, `DaylightUI.Widgets`,
`DaylightUI.Motion`...), each module's parts are `DaylightUI:GetModule(name).ns`, and reading
Daylight UI's files tells you what each does.

**They can break with any update.** Only the calls on this page are promised. Daylight UI's own
functions, tables and frame fields can be renamed, moved or changed in any update, even a small
fix, with no warning: your code then does nothing or errors, and fixing it is up to your addon.
So:

- Check whether a call on this page does the job first, even a little less neatly.
- Read internals defensively: check a table or function is there before using it, so an update
  makes your feature quietly stop rather than throw errors at players.
- Test your plugin after each Daylight UI update.
- Say what you reached in for ([Help](#help)): a call several plugins need is likely to become a
  promised one.

**One thing stays closed: a saved profile is the player's.** A plugin can add a profile, never
replace or delete one. Calls that would (`Profiles.Replace`, `Profiles.Delete`,
`Profiles.ImportInto`, `Profiles.UpdateFromPack`, `Profiles.ResetPreset`, `EditMode.Replace`)
return `false` (or `nil`) and a reason when a plugin makes them, with one line in chat naming
the plugin. To give a player something back (a backup, a shared setup), add it as a new profile
and let them switch to it. A wrap around one of these still runs when the player imports or
resets a profile themselves.

To change what one of Daylight UI's functions does, hook it:

```lua
local UF = DaylightUI:GetModule("UnitFrames").ns.UF
local h = me.Hook(UF, "Layout", function(frame, cfg) ... end)       -- after Daylight UI's
local w = me.Wrap(UF, "PaintName", function(original, frame, ...)  -- around it
    original(frame, ...)
end)
me.Unhook(h)
```

Only Daylight UI's own tables can be hooked: the core `DaylightUI`, a module's `ns`, or a table up
to four tables inside either. A frame or one of the game's tables (even one Daylight UI keeps a
reference to) is refused with one line in chat: hooking the game's would break its own calls.
Several addons can hook the same function. An error in your hook names your addon; a `Wrap` that
errors falls back to Daylight UI's function so the frame keeps working. A hook only reaches callers
that look the function up in its table, as Daylight UI's code does; a copy someone saved before you
hooked keeps the old one.

### Your settings beside Daylight UI's

`me.AddDefaults(module, { key = default, ... })` adds settings to one of Daylight UI's modules:
`API.GetSetting("UnitFrames", "neonGlow")`, saved in the player's profile with Daylight UI's. A key
Daylight UI already has is refused (`false`, one line in chat). While your addon is switched off its
saved values stay, so they come back with it.

### Read settings

- `API.GetSetting(scope, path)`: read only. `API.GetSetting("general", "accent")`,
  `API.GetSetting("UnitFrames", "raid.width")`. `nil` when that module is off.
- `<frame>.separatorPx` (1.29, `"raid.separatorPx"`, `"party.separatorPx"`, `"player.separatorPx"`...):
  the line between the health and a power bar inside the frame, in pixels, 2 unless changed, 0 to
  20. No options row sets it: hold it with `me.Override` when your art needs another gap.
- `API.IsModuleEnabled(name)`: `"UnitFrames"`, `"Nameplates"`, `"ActionBars"`, `"Buffs"`,
  `"Tooltip"`, `"InfoPanel"`, `"Quests"`, `"Chat"`, `"Bags"`, `"Skins"`, `"QoL"`.

### Daylight UI's settings in your own window (1.26)

Show Daylight UI's settings in a window of yours and save them as the player's own, exactly as its
options window does. A setting is found by its options row, so only settings that have one can be
read this way or saved, and each row brings its checks along: its range, its choices, a reload
question, its module told.

- `API.SettingRows(scope, meterWindow)`: every row saving one of `scope`'s settings (`"general"` or a
  module), in the options window's order. Each is your own copy: `{ scope, path, type, label, desc,
  page, group, order, value, default, isDefault, disabled, locked, hidden, heldBy, invert, reload,
  restart }`, plus `min, max, step, unit` for a `"slider"` (`unit` `"%"` means 0 to 1 shown as a
  percent), `choices` (`{ key, text }` each, in the menu's order) for a `"dropdown"` or `"ends"`,
  `alpha` for a `"color"` (`{ r, g, b(, a) }`). `"gradient"` is `{ lo = rgb, hi = rgb }`; `"ends"`
  is a bar end's menu (`"straight"`, `"slash"`, `"backslash"`), which saves two switches.
  `meterWindow`: a damage meter window's id from `API.MeterWindows()`, so the Info Panel's meter
  rows are that window's (left out: the one the Meters page has picked).
- `API.SettingInfo(scope, path)`: one row, the same table, or `nil` when no row saves it. A meter
  window's: its `path` from `API.MeterWindows()` plus the setting, `"meters.windows.w2.rowHeight"`.
- `API.GetDefault(scope, path)`, `API.IsDefault(scope, path)`: as the row's reset arrow sees it.
- `me.SetSetting(scope, path, value)`: saves it, as a click on the row would. `true`, or `false`
  and why: `"no row"`, `"locked"` (the row doesn't apply now), `"hidden"`, `"disabled"`
  (grayed out), `"value"` (the wrong type, out of range, not one of the choices), `"refused"`.
  A slider's value lands on its step. Only from a control the player uses.
- `me.ResetSetting(scope, path)`: back to its default, as the reset arrow does. The same answers.

Values are the row's own, the way the options window shows them: a switch shown flipped
(`invert = true`: the "Gradients" switch on Look › Gradients saves `gradients.off`) takes and gives its shown
on/off; `API.GetSetting` and `SettingChanged` keep giving the saved value. Saving a setting another
plugin holds with `me.Override` takes it back from that plugin, as the player's own change does
(`heldBy` names the plugin holding it).

## Join in: movers, fade, test mode, commands, skins

`API.For("MyAddon")` gives you calls tied to your addon's name. What they make is kept apart from
everyone else's, and errors carry your name.

```lua
local me = API.For("MyAddon")
```

| Call | What it does |
|---|---|
| `me.RegisterMover(frame, key, label, default, opts)` | Your frame gets a handle in `/dui unlock`, with grid snap and magnets, and its spot is saved in the player's profile. `default = { "CENTER", UIParent, "CENTER", 0, 0 }`. `true` once registered, `false` when refused (a key used twice, a missing frame). Since 1.22, `opts = { page, setting, scope }` gives the handle a settings button, as Daylight UI's own have (below). |
| `me.RegisterFade({ key, frames = function() return { f } end, scope, path })` | Your frames follow Daylight UI's fade (out of a fight, mouseover, and so on). `scope`/`path` = where your fade choices sit in your settings, a table `{ mode = "never"|"ooc"|"combat"|"always", alpha, mouseover, delay }`; left out, the usual defaults. `true` once registered, `false` when refused. |
| `me.RegisterTestPart(key, label, available)` | A part that `/dui test` shows. Check it with `DaylightUI.TestPartShown("plugin.MyAddon." .. key)`. |
| `me.RegisterCommand(word, fn, help)` | `/dui <word>` runs `fn(rest)`. `false` when the word is taken. |
| `me.RegisterSkin(addon, fn)` | Dresses another addon's window when that addon loads (below). |
| `me.AddOptionsGroup(pageId, group, after)` | A card of your settings in your own section of the options window (below). |
| `me.On(event, fn)` | `API.On` with your name filled in. |

### A settings button on your mover (1.22)

```lua
me.RegisterMover(MyFrame, "frame", "My Frame", { "CENTER", UIParent, "CENTER", 0, 120 },
    { page = "MyAddon.main", setting = "size" })
```

The handle's settings button then leaves unlock mode and opens the options window on `page`, scrolled
to the `setting` row and flashing it, as the handles of Daylight UI's own frames do. `page` is a page
id: one of your module's pages (`"<Module>.<id>"`) or a Daylight UI page. `setting` is the row's
`key` (leave it out to just open the page). A row you added with `me.AddOptionsGroup` is found in
your own section whatever page you name, never mixed up with a Daylight UI row of the same key; give `scope` when that row saves in a module of yours with another
name than your plugin. While the page isn't there (its module off), the handle has no settings
button. A bad `opts` refuses the mover with one line in chat.

### Cooldown groups that follow your mover

A frame you register with `me.RegisterMover` can be picked as a Cooldown Manager group's
**Attach to** frame, in the Cooldown Manager's layout editor (Edit layout on its page, or `/cdm`).
The group is then placed beside your frame whenever the Cooldown Manager lays out (on aura changes)
and when your frame is moved in Unlock Frames. If your own code moves the frame, the group catches
up at the next layout. Your frame is listed in Attach to under **Other**, by the label you gave it.

- It can be picked only while your frame has a size on screen (a width and a height above 0).
  Picking it while it has none does nothing. A hidden frame that has a size can be picked, and
  groups still follow it.
- If you anchor your mover to a Cooldown Manager piece (a frame of kind `"cdmpiece"`), or to
  anything that hangs from one, groups attached to your mover would make a loop. They sit at their
  saved spot instead, and picking your frame for another group does nothing.
- While a group attached to your mover is selected in the editor, your frame gets the editor's ring
  and name tag. Daylight UI doesn't show your frame for you if it's hidden. Only the Personal
  Display, party and raid frames are shown while they're edited.

### Skin another addon's window

```lua
me.RegisterSkin("SomeAddon", function(Kit)
    if not SomeAddonFrame then return false end   -- not made yet: asked again later
    Kit.Window(SomeAddonFrame)                     -- strips its art, Daylight UI's window look
    Kit.Auto(SomeAddonFrame)                       -- dresses the buttons, boxes, tabs, scroll bars inside
end)
```

`fn` runs once `SomeAddon` has loaded; return `false` to be asked again as more addons load. Returns
`false` when the player has Daylight UI's Skins module turned off. An error in `fn` names your addon
once in chat and stops that skin.

Since 1.22 each skin also gets a switch of its own for the player, named after the addon it dresses:
since 1.30 on a Window skins card on your section's Settings page. It's on unless the
player turns it off (that takes a `/reload`), and while it's off your `fn` never runs. It shows only
while that addon is installed.

What `Kit` offers for the game's own templates:

| Call | For |
|---|---|
| `Kit.Window(frame, opts)` | A whole window: art stripped, the window shell, title font, the close X. `opts.noBackground`, `opts.keep` (texture keys to leave). |
| `Kit.Auto(root, opts)` | Walks a window and dresses every control it finds (buttons, boxes, tabs, checkboxes, dropdowns, scroll bars, item buttons, bars). `opts`: `skip` (a set of frames to leave), `bars`, `rows = false`, `controlsOnly`, `shownOnly`, `depth`. A big window is walked a little each frame, and the walk waits out a fight. |
| `Kit.Panel(frame, opts)` / `Kit.Inset(frame)` | A side panel / an inset, a shade darker. `opts.keep` (texture keys to leave). |
| `Kit.SidePane(pane, skip)` | A detail pane beside a list: art gone, title in the player's font, the rest by `Kit.Auto`. |
| `Kit.Strip(frame, keep)` | Hides a frame's textures. `keep`: a set of textures to leave. |
| `Kit.Font(fs, size, color)` | The player's font on a font string. |
| `Kit.Light(fs, color)` | Repaints dark text (written for the game's parchment) light. |

Controls of the game's templates, one at a time:

| Call | For |
|---|---|
| `Kit.Button(btn)` | A button: the hover trace in the accent. |
| `Kit.Close(btn)` | A close X. |
| `Kit.Tab(tab, isSelected)` / `Kit.SideTab(tab, isSelected)` | A tab along the bottom / a side tab with an icon. |
| `Kit.Check(cb)` | A checkbox, as a switch. |
| `Kit.EditBox(eb)` | A text box. |
| `Kit.Dropdown(dd)` | A dropdown. |
| `Kit.IconButton(btn, pad, file)` | A small icon button: art gone, the icon in the text color. |
| `Kit.PageButton(btn, dir)` | A Prev / Next button, `dir` = `"left"` or `"right"`. |
| `Kit.CollapseButton(btn)` | A + / - button on a list's heading. |
| `Kit.Item(btn)` | An item button: the icon cropped, the item's quality outline. |
| `Kit.Slot(slot)` | An equipment slot. |
| `Kit.StatusBar(bar, color)` / `Kit.ProgressBar(bar)` | A status bar / a bar drawn with textures, in the bar look. |

Lists and scroll bars:

| Call | For |
|---|---|
| `Kit.ScrollBar(bar)` | A scroll bar, old (named) or new (`Track`/`Thumb`): a thin pill, the arrows out of sight but still there. `Kit.Auto` finds them by itself. |
| `Kit.EachRow(box, fn, key)` | A `ScrollBox` list: `fn(row)` for every row now, and again after each update of the list (rows are reused, so this is how they stay dressed). `key`: a name of your own, so a second `fn` on the same list runs too. |
| `Kit.Row(row, keep, selected, shell)` | One list row: the row look. `selected` = `function(row) return isPicked end`, or the game's selection texture (shown = picked); `shell = false` for a plain line (a wash under the mouse) instead of a box. After the pick changes, `Kit.RepaintRow(row)` (or `Kit.RepaintRows()` for all). |
| `Kit.ListRow(row)` | A row of a list like the character window's reputation or skills: a heading with its +/-, or an entry with its bar. |
| `Kit.RowIcons(row)` | Every icon in a row, cropped. |

```lua
me.RegisterSkin("SomeAddon", function(Kit)
    if not SomeAddonFrame then return false end
    Kit.Window(SomeAddonFrame)
    Kit.EachRow(SomeAddonFrame.ScrollBox, function(row)
        Kit.Row(row, nil, function(r) return r.isSelected end, false)
    end)
    Kit.ScrollBar(SomeAddonFrame.ScrollBar)
end)
```

### Add a card of settings

Your options always stay in your own section under Plugins. Since 1.30 nothing of a plugin's goes on
Daylight UI's own pages: a group, a page or a window card that asks for one lands in your section
instead, and anything put straight into Daylight UI's page tables is taken out again.

```lua
DaylightUI:RegisterPlugin("MyAddon", { needs = { 1, 1 } })
DaylightUI:RegisterModule("MyAddon", { plugin = "MyAddon", label = "My Addon",
    defaults = { showHots = true, size = 10 } })

me.AddOptionsGroup("MyAddon.main", {
    label = "HoT markers",
    items = {
        { type = "toggle", key = "showHots", label = "Show HoT markers", desc = "A dot for each of your HoTs.", default = true },
        { type = "slider", key = "size", label = "Size", min = 6, max = 20, step = 1, default = 10,
          disabled = function(get) return not get("showHots") end },
    },
})
```

The group shows as a card titled "HoT markers". The page is one of yours (`"<Module>.<id>"`). Any
other page id, a Daylight UI page included (`"UnitFrames.raid"`, as older plugins ask for), puts the
card on a Settings page at the end of your section. Rows with a `key` save in your module's settings (`API.GetSetting("MyAddon", "showHots")`), in the player's profile. Row types:
`toggle`, `slider` (`min`, `max`, `step`), `dropdown` (`values = { key = "Shown word" }`), `color`
(`{ r, g, b }`), `button` (`func`), `text`, and since 1.22 `custom` (below). `disabled` and `hidden` take a function of `get`. A row
that isn't right is left out with one line in chat; it can't break the page.

Where it lands: a page's cards flow into columns (two at the window's default size, more when it is
wider), each card into the shortest column. Your card follows the card named by `after`, or goes
last, and joins that card's tab on a page with tabs; it never starts a tab of its own. Keep it short
(a few rows): a long card makes the player scroll. `wide = true` on the group spans every column;
use it only for something that needs the width. A group's `switch` (an on/off on the card's title)
works on your own pages, not on a group added this way.

Every row:

| Field | For |
|---|---|
| `type` | One of the types above. |
| `key` | Where its value is saved in your module's settings (`"size"`, or a path `"bar.size"`). Not on `button` and `text`. |
| `label` | Its name, a few words. |
| `desc` | One or two sentences under it: what it does, in play. |
| `default` | Its value before the player changes it. On `AddOptionsGroup` rows; on a module's own pages the module's `defaults` hold it. |
| `disabled`, `hidden` | `function(get) return ... end`: dimmed / gone while true. `get(key)` reads your settings. |
| `min`, `max`, `step`, `unit` | Sliders. `unit`: `"px"`, `"%"` or `"x"`. |
| `values` | Dropdowns: `{ key = "Shown word" }`. |
| `func` | Buttons: runs on a click. |
| `reload = true` | The change takes a `/reload`: the page says so. |
| `build`, `update`, `height` | `custom` rows (1.22), below. |

**Custom rows (1.22).** For anything the other types can't show (a list of spells, an editor, a
preview of your own), a `custom` row hands you the row to draw in, the card's full width:

```lua
{ type = "custom", label = "Tracked spells",                  -- the label is only for errors
  build = function(row) MyAddon:BuildList(row) end,           -- once, when the page is first built
  update = function(row) MyAddon:FillList(row) end,           -- each time the page refreshes
  height = function(row) return 24 * #MyAddon.spells + 8 end } -- its height; one row's when left out
```

Draw with `API.Text`, `API.Button`, `API.Switch`, `API.Input` and the rest so it looks like the page
around it. A card holding a custom row spans every column. Your functions run under your addon's
name: an error is said once and leaves the row empty, and the rest of the page keeps working. Search
finds the page and its other rows, never what you draw yourself.

A font picker, each font shown in itself (the one Daylight UI's own pages use): `API.FontRow(key,
label, desc)` returns the row. Its value is a font's key, `"general"` = the player's font (use that
as its default); `API.FontFile(value)` turns it into a path for `SetFont`.

```lua
me.AddOptionsGroup("MyAddon.main", { label = "My Addon", items = {
    API.FontRow("font", "My Addon's font", "The font of My Addon's window."),
    { type = "button", label = "Reset my window", func = function() MyAddon:Reset() end },
} })
-- defaults = { font = "general" } in your module
myText:SetFont(API.FontFile(API.GetSetting("MyAddon", "font")), 13, "")
```

A module's own pages (`RegisterModule`'s `options`) take the same rows:

```lua
options = { pages = {
    { id = "main", label = "My Addon", desc = "One line under the page's title.",
      groups = {
          { label = "Window", switch = "enabled", items = {   -- enabled: a toggle row below
              { type = "toggle", key = "enabled", label = "My window", desc = "Shows My Addon's window." },
              ...rows... } },
          { label = "Look", items = { ...rows... } },
          { label = "Sounds", tab = "Sounds", items = { ...rows... } },   -- a second tab
      } },
} }
```

Each page is listed in the options window's rail under a Plugins heading, after Daylight UI's own
groups, in your plugin's section (its title, with a diamond in your plugin's `color`). Its id is
`"<Module>.<id>"` (`"MyAddon.main"`), which `AddOptionsGroup` and `API.OpenOptions` take too.

On your own pages a card may also take:

- `switch = "<key>"`: a toggle row on that card (with that `key`) moves onto the card's title line,
  and while it is off the card closes to its title. Its other rows still need their own `disabled`,
  since search shows them without the card.
- `tab = "Name"`: this card starts a tab; the cards after it belong to it until the next `tab`.
  Cards before the first `tab` join it, so name the first tab on the first card. A tab's cards are
  made the first time it is picked, so a `custom` row's `build` waits until then.
- `wide = true`: the card spans every column. A card with a `custom` row is wide by itself; give
  the row `fits = true` when it reads fine a column wide.
- `search = "words"` on a row: more words search finds it by (a `custom` row is found only so).

**A live sample above your page (1.22),** like the one over Daylight UI's frame pages: give the page
`sample = function(parent) ... end`, returning `{ frame, Refresh }`. `frame` is a frame you made on
`parent`; `Refresh(width, room)` draws it `width` wide, at most `room` high, and returns the height it
used (0 hides the strip). It's made once, the first time the page shows, and `Refresh` runs each time
the page lays out, so a change to a setting shows in it at once. `hint` (a short line under it) is
optional. An error in either is said once and the page shows no sample.

Page ids, by the rail group each is listed in (a page's id never changes when it moves group):

| Group | Page ids |
|---|---|
| Look | `appearance`, `gradients`, `fade`, `layout` |
| Unit frames | `UnitFrames.player`, `.target`, `.focus`, `.party`, `.raid`, `.raid20`, `.raid40`, `.arena`, `.targettarget`, `.focustarget`, `.partyTarget`, `.pet`, `.pettarget`, `.colors` (Shared look), `.portraits`, `.castbars`, `.swing`, `.druidbars`, `.personal`, `.extras`, `.clickcast`, `.auralists`, `.leader` |
| Action bars | `ActionBars.barlayout` (Bars), `ActionBars.bars` (Button look), `ActionBars.menus`, `cdm.layout` |
| Nameplates | `Nameplates.plates`, `.target`, `.bars`, `.threat`, `.cast`, `.auras`, `.friendly` |
| Buffs and alerts | `Buffs.buffs`, `Buffs.debuffs`, `Buffs.categories`, `Procs.alerts`, `Procs.general`, `combattext`, `damage` |
| Minimap and info | `InfoPanel.map`, `.panel`, `.xp`, `.meter`, `.data`, `.databar`, `QoL.loot`, `QoL.zone`, `QoL.flight` |
| Quests | `Quests.tracker`, `.navigation`, `.map`, `.colors`, `InfoPanel.tracker` |
| Chat, Tooltips | `Chat.chat`, `Tooltip.tooltip` |
| Bags | `Bags.bags`, `.bags_bank`, `.bags_viewer`, `.bags_categories` |
| Game windows | `Character.window`, `NPC.window`, `windows` (More windows), `AuctionHouse.window`, `.trade`, `.prices`, `Skins.skins`, `Skins.rolls` |
| Automations | `QoL.qol`, `QoL.scenes` |
| Controller (only while the game's gamepad mode is on) | `ActionBars.controller`, `ActionBars.controllerhud`, `controllerlayout`, `Tooltip.controller` |

`after` = the label of a card on that page to follow. A page that isn't there yet (its module
turned off) gets the group when it appears. The `"plugins"`, `"profiles"` and `"gradients"` pages
build their own cards and take none: asked for one, you get `false` and one line in chat. Home,
What's new and Supporters are not settings pages: put your group on one of the pages above.

## Your data in a data text slot

Daylight UI's data texts (the strip under the minimap and the data bar along the bottom) take any
[LibDataBroker-1.1](https://github.com/tekkub/libdatabroker-1-1) object, the way most data bars do.
Make one and it shows up in every slot menu (Minimap and info › Data texts), under its label, beside
Daylight UI's own texts. Nothing else to call, and no Daylight UI needed to make it: the same object
works in any other broker display.

```lua
local ldb = LibStub("LibDataBroker-1.1")
local obj = ldb:NewDataObject("MyAddon", {
    type = "data source",                    -- or "launcher": shows its label and takes clicks
    label = "Kills",                         -- the word before the text (dropped on a narrow strip)
    text = "0",                              -- what it shows; or value = 0, suffix = "kills"
    icon = "Interface\\Icons\\Ability_Rogue_Ambush",   -- shown when the player has icons on
    OnClick = function(slot, button) end,     -- "LeftButton" or "RightButton"
    OnTooltipShow = function(tooltip)         -- your lines, under your label in Daylight UI's tooltip
        tooltip:AddLine("Kills this session")
    end,
})
obj.text = "12"   -- every slot showing it redraws (changes are gathered a tenth of a second)
```

- Ship LibDataBroker-1.1 (and LibStub, CallbackHandler-1.0) in your addon: Daylight UI only reads it.
- Text can carry color codes; with none, the text takes the player's accent like Daylight UI's own.
- `OnEnter(slot)` / `OnLeave(slot)` instead of `OnTooltipShow` hand the hover to you (your own
  tooltip library). `iconCoords`, `iconR`/`iconG`/`iconB` are followed; your icon keeps its colors.
- An object made after login (an addon loaded on demand) joins the menus then. A slot the player set
  to it stays empty until it's made, then fills.
- `OnClick` runs from a plain button: no protected actions (casting, using items) from it.

### A data text of Daylight UI's own kind (1.6)

The way ElvUI's `DT:RegisterDatatext` works, without LibDataBroker: Daylight UI draws it, redraws
it on your events and builds its tooltip in its own look.

```lua
local me = DaylightUI.API.For("Angler")
me.AddDataText("fish", {
    label = "Fish",                               -- its name in the slot menus
    events = { "BAG_UPDATE_DELAYED" },            -- redrawn on these (or "BAG_UPDATE_DELAYED LOOT_CLOSED")
    text = function() return "Fish", GetItemCount(6303) end,   -- label, value[, r, g, b]
    tooltip = function(tip)                       -- tip.Title, tip.Line(label, value), tip.Text, tip.Hint
        tip.Line("Raw Slitherskin", GetItemCount(6303))
        tip.Hint("Click: open your bags")
    end,
    click = function(button, slot) ToggleAllBags() end,
})
me.UpdateDataText("fish")   -- redraw it now, from anywhere
```

| Field | What it does |
|---|---|
| `label` | Its name in the menus (needed). |
| `text()` | Returns `label, value, r, g, b` (needed). The label is tan and drops first on a narrow strip; the value takes the accent at its slot unless you give a color. Plain strings or numbers only: a secret shows nothing. |
| `events` | Game events that redraw it. `onEvent(event, ...)` runs first, to keep your own state. |
| `poll` | `true`: redrawn twice a second (a clock). Use events when you can. |
| `tooltip(tip)` | Your lines; the label is its title. |
| `click(button, slot)`, `wheel(delta, slot)` | Plain buttons: no protected actions. |
| `icon` | A texture (or a function returning one), shown where the player has icons on. |
| `sample` | What it shows in test mode. |

It's saved as `"Angler:fish"`, so a player's pick stays put across updates. An error in your
functions is named once in chat and the other texts keep going.

### Data panels of your own (1.6)

The way ElvUI's `DT:RegisterPanel` works: slots on a frame of yours, drawn like Daylight UI's strip.
The player Shift+right-clicks a slot to pick its text from every data text there is (Daylight UI's,
yours, other plugins', broker objects); the picks are kept in their profile.

```lua
local strip = CreateFrame("Frame", nil, UIParent)
strip:SetSize(360, 20)
strip:SetPoint("BOTTOM", 0, 4)
API.Skin(strip)
me.AddDataPanel("bottom", strip, { count = 3, slots = { "gold", "Angler:fish", "bags" } })
```

`count` 1-5, `slots` the first picks, `labels` (`false` drops the words), `icons`, `textSize`. The
slots follow the frame's size and show while it does. Needs the Info Panel module on.

## The damage meter (1.6)

Daylight UI's meter reads the game's own damage meter. These calls see what its windows show, and
the meter rows take `Paint` like the other frames.

| Call | What it does |
|---|---|
| `API.MeterWindows()` | Every meter window: `{ id, kind, name, mode, path }` each (`path` since 1.26: where its settings live, for `API.SettingInfo`). `id` is `"main"` (the panel's meter), `"threat"`, or the player's own (`"w2"`...); `kind` is `"meter"`, `"threat"` or `"summary"`. |
| `API.GetMeterWindow(id)` | The window's frame, to put something beside it. |
| `API.MeterRows(id)` | Everyone it shows now, in order: `{ rank, name, class, amount, perSecond, isMine, guid, mode, window, sample }`. In a fight names and amounts can be secrets: hand them to `SetText` or a bar, never compare them. |
| `API.MeterModes()` | Every mode: `{ key, name, group }` (`"damage"`, `"dps"`, `"healing"`, `"deaths"`...). |
| `API.SetMeterMode(id, mode)` | Switches a meter window's mode, as its header's menu does. |
| `API.ResetMeters()` | Clears every fight, as the reset button does, without asking. |
| `API.OpenMeterBreakdown(id, rank)` | Opens the spells, targets and death log of the player at `rank`, as a click on their row does. |
| `API.MeterBreakdown(id, rank)` (1.25) | The same as data: `{ key, spells, targets, deaths, why }`. A spell is `{ name, icon, id, amount, rate, overkill, avoidable, deadly }`, a target `{ name, class, amount }`, a death's line `{ ago, spell, icon, id, source, amount, heal, hp, overkill, killing }` (the killing blow last). A list that can't be read now is `nil`, and `why.<list>` is `"wait"` when it comes after the fight (targets always wait in a fight: they're merged by name). In a fight names and amounts can be secrets. Every list is your own copy. |
| `API.MeterFights(id)` (1.25) | The fight menu's choices: `{ key, text, fight, session, picked }` each, Overall and Current first, then each earlier fight the game kept. |
| `API.PickMeterFight(id, key)` (1.25) | Shows one of those, as a pick from the menu does (with "same fight in every window" on, the other windows follow). |
| `API.SetMeterSession(id, session)` (1.25) | A meter or fight summary window on `"current"` or `"overall"`. |
| `API.ReportMeterPlayer(id, rank)` (1.25) | Opens the report window for the player at `rank`, as Shift-click on their row does. The player picks where it goes and presses Send. |
| `API.MeterPresets()` (1.25) | What a new window can start as: `{ key, label, kind }` each (`"damage"`, `"healing"`, `"summary"`...). |
| `API.AddMeterWindow(preset)` (1.25) | A new window of the player's own, shown at once: its id, or `nil` when they have the most there can be (10). |
| `API.RemoveMeterWindow(id)`, `API.RenameMeterWindow(id, name)`, `API.MoveMeterWindow(id, -1 or 1)` (1.25) | As the player's own clicks on Minimap and info › Meters, and saved the same way. The panel's meter and the threat meter can't be removed or moved. |

Each row of `API.MeterRows` also has a `key` (1.25): who it is, the same before, in and after a
fight while names and the order change. `"p:<GUID>"` for a player, `"c:<id>"` for a mob,
`"d:<recap>"` for a death in Deaths mode (each death its own row). It's `nil` when the row can't be
told apart for sure: two players of one class in a fight, or a mob in a fight. Never a wrong key.

Events (`API.On`): `MeterFightStarted`, `MeterFightEnded` (seconds, once the game has filed the
fight) and `MeterReset`.

```lua
-- Say your place after each fight.
me.On("MeterFightEnded", function(seconds)
    for _, row in ipairs(API.MeterRows("main") or {}) do
        if row.isMine then print(("You were #%d"):format(row.rank)) end
    end
end)
```

Paint kind `"meterrow"`: parts `bar`, `fill`, `back`, `name`, `amount`, `rank`, `icon`; `info` is a
`MeterRows` entry. It's painted when the row shows someone else, a class or mode changes, or a
setting does, never on every redraw. Claims honored: `fill`, `name`, `amount`.

```lua
-- Your own row's bar in gold.
me.Paint("meterrow", function(row, parts, info)
    if info and info.isMine then parts.fill:SetVertexColor(1, 0.8, 0.2) end
end)
```

## Tooltips (1.7, 1.12)

Daylight UI has two looks for tooltips, and the player picks one: **Rich**, its own cards drawn over
the game's tooltip (a header with an icon and tags, rows, bars, value tiles), and **Simple**, the game's
tooltip in Daylight UI's look. One plugin works in both: say what your lines are, and each look draws
them its own way.

```lua
me.AddTooltipLines("item", function(lines, data)
    if data.itemID ~= 6303 then return end
    lines.Row("Fish caught", MyAddon.caught)            -- a label and its value
    lines.Bar("Collection", MyAddon.have, MyAddon.of)   -- a row with a thin bar under it
    lines.Tag("Rare find", { 0.3, 0.6, 1 })             -- a tag beside the card's own
end)
```

`kind` is `"unit"` (`data.unit`), `"item"` (`data.link`, `data.itemID`), `"spell"` (`data.spellID`,
auras too), and since 1.12 `"world"` (a node, a chest, a mailbox: `data.name`) and `"compare"` (the
compare tooltip of what you have on: `data.link`, `data.itemID`; `"item"` runs there too). `data.style`
(1.12) is `"rich"` or `"simple"`.

| Piece | Rich | Simple |
|---|---|---|
| `lines.Line(label, value, color)` / `lines.Row(...)` (1.12) | a row: label soft white, value white or `color` | a line with two sides |
| `lines.Text(text, color)` | a sentence, wrapped | the same |
| `lines.Hint(text)` | small, in the accent | a line in the accent |
| `lines.Gap()` | a little room | a blank line |
| `lines.Bar(label, value, max, color)` (1.12) | a row "value / max" and a thin bar in `color` (or the accent) | "label  value / max" |
| `lines.Tag(text, color)` (1.12) | a tag in the card's header | a line |
| `lines.Chip(text, color)` (1.31) | on a `"compare"` tooltip, a chip in the "If you swap" row at the bottom, after the game's own stat changes; yours alone still gets the row. On any other tooltip, a sentence | a line |
| `lines.Section(title)` (1.12) | a small heading in the accent | a line in the accent |
| `lines.Tiles({ { value, caption, color }, ... })` (1.12) | value tiles side by side | one line, "value caption · value caption" |

```lua
me.AddTooltipLines("compare", function(lines, data)
    if data.link and MyAddon:WouldLose(data.link) then lines.Chip("- Set bonus", API.Colors().BAD) end
end)
```

Colors are `{ r, g, b }`. A line already there is never added twice, so it's fine that item tooltips
refill several times a second. A value the game keeps secret comes as `nil`. On the Rich card your
pieces show even when the player hides other addons' lines, and in a fight, when the tooltip's lines
are secret, the card is only a frame around the plain lines. `API.Off(handle)` stops it. Nothing runs
while another addon (PrettyTooltip) styles the tooltips instead.

`API.TooltipStyle()` (1.12) is `"rich"`, `"simple"`, or `nil` while Daylight UI's tooltips are off;
the event `TooltipStyleChanged(style)` says when the player switches.

**Painting the Rich card** (1.12): `me.Paint("tooltip", fn, { owns = { ... } })`, as in
[Paint](#paint-your-look-on-daylight-uis-frames). Parts: `panel` (the card), `light` (the colored line
along its top: a list of two textures), `banner` (the header's wash: a list of two), `icon`, `title`,
`bar` (its first bar), and since 1.13 `dps` (a weapon's damage per second, the big line under the header). `info = { kind, style, unit | link | spellID }`, `kind` being `"unit"`,
`"item"`, `"spell"` or `"other"`. It runs each time the card is laid out for something new or its
lines change, never on the refills that change nothing. Claims honored: `light`, `bar` and `title`.

## The setup guide (1.7)

```lua
me.AddSetupStep({
    id = "look", title = "Angler", desc = "How the fishing bar looks.",
    groups = { { label = "Size", rows = { { "Angler", "barSize" } } } },
    onFinish = function() MyAddon:SetUpOtherAddons() end,
})
```

Your page comes after Daylight UI's own pages, before Finish. `groups` are the guide's own: `rows`
of `{ scope, key }` for settings on an options page (your module's, through `AddOptionsGroup` or
your own page). The player's picks are a draft until Finish, and X takes them all back, yours
included. `onFinish` runs on Finish (set up other addons there); Finish then asks for a reload.
`quick = true` puts it in Quick setup too.

Since 1.10 a page can show anything, with or without `groups` (drawn in this order, above them):

| Field | What it shows |
|---|---|
| `text` | A paragraph, wrapped to the page. |
| `image`, `imageHeight`, `imageCoords` | A picture (a file path or id) across the page, 140 high unless you say. |
| `buttons = { { text, onClick, main, done } }` | A row of Daylight UI buttons. `onClick` runs at once (not a draft); return a short sentence, or give `done`, and it shows beside them ("Chat set up"). `main = true` lights one. |
| `build = function(holder, width) ... return height end` | Anything else: draw into `holder` (a plain frame `width` wide) and return the height you used. Set `holder.Refresh` to run each time the page shows. Use `API.Button`, `API.Text` and the rest so it looks like the guide. |

## Your own setup guide (1.10)

Like ElvUI plugins' installers: your own pages in the setup guide's window, shown once Daylight UI
is set up on the character (right after its guide, or at the next login after its reload).

```lua
me.AddInstaller({
    version = 1,        -- raise it to show the guide again to characters that went through it
    pages = {
        { title = "Welcome to Angler", desc = "A few things before you fish.",
          text = "Angler adds a fishing bar and a catch log.",
          buttons = { { text = "Set up chat", onClick = function() MyAddon:SetUpChat() return "Chat set up" end } } },
        { title = "Size", groups = { { label = "Size", rows = { { "Angler", "barSize" } } } } },
    },
    onFinish = function() MyAddon.db.installed = true end,   -- return true to ask for a reload
})
```

Pages take the same fields as `AddSetupStep` (`groups`, `text`, `image`, `buttons`, `build`, plus
`title` and `desc`). Several plugins' guides show one after another, each with its own steps, then
one reload for all of them if any asked (`reload = true`, `true` back from `onFinish`, or a setting
that needs one). The tour is offered after them.

- `title` defaults to your plugin's; it shows beside each page's title.
- Seen once per character at each `version`; `account = true` makes it once per account.
- Settings rows are a draft until Finish. Closing the window takes them back and counts as seen,
  so a player who closes it isn't asked at every login.
- `me.ShowInstaller()` opens it again (from a command of yours, say). The Plugins page has a
  "Setup guide" button for it too. False when the window is busy or no page can show.

## The Cooldown Manager (1.7, 1.14)

| Call | What it does |
|---|---|
| `API.GetCooldownPiece(spellID)` | The frame of the piece showing that spell, while it's placed and shown. Any rank of the spell finds it, and so does the piece's key. |
| `API.CooldownPieceInfo(frame)` | `{ key, spellID, shape ("icon" or "bar"), drawnBy, chain }`. `chain` (1.14) is the key of the first piece of its group, so pieces with the same `chain` sit together. |
| `API.CooldownState(what)` (1.14) | What a shown piece reads right now, by its frame, a spell id (any rank) or its key. A fresh table: `key`, `spellID`, `shape`, `drawnBy`, `chain`, `ready` and `onCooldown` (a real cooldown, never the global one), `usable` (castable now), `noPower` (only short of power), `proc` (the game's spell alert is on it), `buffUp` (its buff or debuff, as the game's own Cooldown Manager sees it), `glowing` (one of Daylight UI's glows is on). `nil` for a spell with no piece on show. |
| `API.OpenCooldownEditor()` (1.14) | Opens the layout editor, as `/cdm` does. `false` in a fight or with Daylight UI's Cooldown Manager off. |
| `me.WatchCooldown(what, handlers)` (1.14) | One spell's moments in one call. `what` is a spell id (any rank) or a piece key. `handlers` can hold `ready`, `started`, `usable`, `buffUp`, `buffDown` (each gets spellID, key), `proc` (spellID, key, on), and `changed(state)`, called once at once with `API.CooldownState`'s table (if the piece shows) and again after each moment. Returns a handle for `API.Off`, or `nil` for an unknown moment or nothing to watch. |

Each placed piece is a frame of kind `"cdmpiece"` (its `unit` is the piece's key): `FrameMade`,
`FrameUnitChanged`, `FrameRemoved` as pieces are placed and taken away, and `API.Attach` and
`API.Glow` work on it. Whatever draws inside the piece (often the game's own icon) is not yours to
change: draw on the `API.Attach` holder.

Events, each with the spell id and the piece's key: `CooldownStarted` and `CooldownReady` (1.7),
the moments Daylight UI's own ready light runs; and since 1.14 `CooldownUsable` (it turns castable
while off cooldown: a block for Revenge, a low target for Execute; not just rage coming back),
`CooldownProc` (the game's spell alert came on or went off, with `true` or `false`; few spells
have one on WoW: Forever), `CooldownBuffUp` and `CooldownBuffDown` (as the game's own item says,
so a debuff on your target counts, and it follows a target swap).

Every answer is a plain value, never a secret one, so you can compare them and use them in an `if`
in a fight. Where the game won't say (it keeps some values secret), the answer is `nil`, never a
guess. A buff-only piece hides while its buff is down (unless its group shows missing buffs), so
it has no piece on show then: `CooldownState` is `nil`, and `CooldownBuffDown` came just before.

```lua
local me = API.For("MyPlugin")
me.WatchCooldown(12294, {   -- Mortal Strike, any rank
    ready = function() API.Glow(API.GetCooldownPiece(12294), true) end,
    started = function() API.Glow(API.GetCooldownPiece(12294), false) end,
    changed = function(state)
        if state and state.usable and not state.onCooldown then
            -- castable right now
        end
    end,
})
```

## The bags (1.7)

```lua
me.AddBagGroup("fishing", { label = "Fishing", match = function(item)
    return item.itemID == 6256 or item.itemID == 6365   -- poles
end })
```

Your group shows in the Categories view after the player's own groups, before Daylight UI's, and
takes what `match` says (a pinned item and the player's own searches win). `item` has `itemID`,
`link`, `name`, `quality`, `classID`, `subClassID`, `count`, `maxStack`, `bound`, `bindType`,
`itemLevel`, `questItem`, `craftingReagent`, `recent`. The player can rename and move it but not
delete it: it goes with your addon. `me.RemoveBagGroup(key)` takes it away; `API.RefreshBags()`
sorts again when your `match` would answer differently.

## The buffs (1.7)

```lua
me.AddBuffCategory("food", { label = "Well Fed", spells = { 24870, 25661 }, color = { 0.9, 0.6, 0.2 } })
```

A category of yours on the buff bar, made once in the player's list (then theirs: move, recolor, hide
or delete it), holding those spells by id, so it sorts in fights too. Called again it updates the
spells. A buff the player moved by hand stays where they put it. The bars' holders are frames of
kind `"buffbar"` (`"buff"` and `"debuff"`) to attach to; the game's buttons inside lock in fights,
so never touch those.

### Missing buffs of your own (1.17)

```lua
me.AddBuffReminder("ward", { label = "Frost Ward", spells = { 6143, 8461, 8462 },
    when = function() return IsInInstance() end })
me.RemoveBuffReminder("ward")
```

An icon of yours in the missing-buffs row, shown while none of `spells` is on the player and
`when()` (optional) returns `true`. It follows the row's own rules: in a group (or solo, when the
player allows it), never while resting, dead or traveling, and never added in a fight. A click casts
the highest of `spells` the player knows (none known: it shows but can't be clicked). `icon` is
optional (the first spell's by default). Its key in the row is `"<your plugin>:<key>"`, and calling
`AddBuffReminder` again replaces it. `when` runs on every look at the row (an aura change, a roster
change), so keep it cheap; an error in it is reported and the icon stays away. Under the game's
aura restrictions the icon only shows when every spell's aura is readable, so it never cries wolf.

## Aura filters on party and raid frames (1.7)

```lua
me.AddAuraFilter("walls", { label = "Big defensives", spells = { 871, 498, 642 } })
me.AddAuraFilter("hots", { label = "My HoTs", spells = { 774, 8936 }, mine = true })
```

Your list shows up as one more choice in the Filter dropdown of the party and raid aura rows
(Buffs, and the extra rows added in Design mode), next to "Heals and shields" and the others.
`what` = `"buffs"` (the default) or `"debuffs"`; `mine = true` shows only the ones the player cast.
The game matches by spell id, so list every rank. It works in fights too.

On group members the game only lets addons pick out debuffs it marks as never secret (Sated,
Exhaustion and the like), so a boss's debuffs can't be listed: any other debuff id is left out, and
a list with none left returns `false`. Buffs are always fine. The game fixes a row's spells the
first time it shows, so register your lists when your addon loads; a list changed after that applies
after a `/reload`. Called again with the same key, it replaces the list.

## Auras on your own frames (1.25)

```lua
local row = me.AuraRow(MyFrame, "target", { kind = "debuffs", size = 24, count = 6, only = "watch" })
row:SetPoint("BOTTOMLEFT", MyFrame, "TOPLEFT", 0, 4)
```

A row of auras built and styled by Daylight UI the way a unit frame's are: the game's own aura
container, so it works in every fight and under every restriction, in the player's aura look. `kind`
is `"buffs"` (every buff) or `"debuffs"` (yours first, then the ones the player can dispel, then the
rest); `size` the icon width; `count` how many of each part show (8); `grow` `"right"` or `"left"`;
`down` for rows that start at the top; `hide` and `only` one of the player's aura lists
(`API.AuraLists()`: `{ id, name, mode }` each). Place the holder you get back, never the
`row.container` inside it (the game refuses anchors on a container). `row.SetUnit(unit)` points it
at someone else. The icons are kind `"aura"` for `Paint`, like Daylight UI's own.

## Click-casting on your own frames (1.25)

`local h = me.ClickCast(button)` puts the player's click-cast bindings (Unit frames › Click-casting)
on your secure unit button, and keeps them there when they change: written out of combat, the way
Daylight UI's own frames get them. A group header (a `SecureGroupHeaderTemplate` with its `template`
attribute set) gives them to every button it has and to the ones it makes in a fight. With Clique
loaded, your button goes in Clique's list instead. `false` for a frame that can't cast (not
protected) or with the Unit Frames module off. `API.Off(h)` takes the bindings off again after the
fight.

## Frame styles (1.8)

```lua
me.AddFrameStyle("slim", {
    label = "Slim",
    desc = "Slim: a thin bar with the name above it and the power as a line under it.",
    row = true, line = true, ring = 0.5,
    sizes = { player = { height = 18, powerHeight = 4, tabHeight = 14 },
              party = { height = 16, powerHeight = 3, tabHeight = 12, spacing = 40 } },
})
```

Your style joins Daylight and Ribbon in every Frame style menu (Unit frames › Shared look, and each of the player,
target, focus, party and PvP frame pages) and as a card on the setup guide's Frames page. It's built
from the pieces Daylight UI's frames already have, so every option keeps working in it:

- `row = true`: the name and health number sit on a bare row above the bar instead of in the name tab.
- `line = true`: the power is a thin line hung under the frame instead of a bar inside it. Cast bars,
  combo points, aura rows and party pets keep clear of it.
- `ring`: the portrait ring's radius as a share of the whole frame with its row and line (0.3 to 1,
  Ribbon uses 0.56), centered on it. Leave it out and the ring follows the frame as in Daylight.
- `rowAlways = true` (1.29): the row stays whatever the name and health text settings are.
- `rowNumber = false` (1.29): the health number stays on the bar instead of moving to the row.
- `lineEnds = "square"` (1.29): the power line gets straight ends under an angled frame.
- `frames = { "party" }` (1.29): the style is offered only in those frames' own Frame style menus
  (`player`, `target`, `focus`, `party`, `arena`) and keeps heights only for them. It is never
  listed as the style for every frame or as a setup guide card.
- `sizes`: each frame's own heights in your style (`height`, `powerHeight`, `tabHeight`, and the
  party's `spacing`). Daylight's fill in the rest. Each style keeps its own heights, so a player's
  changes to yours stay yours.

Then give it its look with `me.Paint`: each unit frame's parts say which `style` it wears, so paint
only those, and use `row` and `line` for the pieces your style adds.

```lua
me.Paint("unit", function(frame, parts)
    if parts.style ~= "MyPlugin:slim" then return end
    -- your colors and textures here
end)
```

To wear your style while your addon is on and hand the profile back untouched (1.29), hold the
frame's `style`, `sizesFor` and heights together in one `me.Override`. With `sizesFor` in the same
batch the player's saved heights for their own style are never rewritten, and `API.Off` puts
every key back:

```lua
local key = "MyPlugin:slim"
held = me.Override("UnitFrames", { ["party.style"] = key, ["party.sizesFor"] = key,
    ["party.height"] = 25, ["party.powerHeight"] = 4, ["party.tabHeight"] = 13, ["party.spacing"] = 30 })
```

The style's key is saved as `"<your plugin>:<key>"`. With your plugin off, frames that wore it
show Daylight until it's back, with their heights kept. Register it when your addon loads; called
again with the same key, it updates the style.

## Shell styles (1.20)

```lua
me.AddShellStyle("hard", {
    label = "Hard",
    desc = "Square black borders with a hard drop shadow.",
    hide = { "border", "band", "shadow" },   -- Daylight UI's pieces you draw yourself
    layout = function(layer, look)
        -- layer: a frame over the shell, yours: make textures once, place them each call
        layer.edge = layer.edge or layer:CreateTexture(nil, "BORDER")
        layer.edge:SetAllPoints()
        layer.edge:SetColorTexture(unpack(look.border))
    end,
})
```

Your style joins Daylight in Look › Appearance · Borders and shadows (the Shell style menu shows
once a plugin adds a style) as `"YourPlugin:hard"`. Picked, it draws every frame and window Daylight
UI makes: unit frames, bars, plates, windows, panels, tooltips.

- `hide`: any of `"border"` (the outline and its corners), `"band"` (the heavy border's warm band and
  lit line), `"shadow"` (the border glow too), `"background"`, `"bevel"`. Daylight UI still lays them
  out, then hides them.
- `layout(layer, look)` runs after each layout of a shell: when it's made, resized, and on every
  look change. `layer` is a frame of the shell's own, the same size; keep your textures on it and
  place them again each call. `look`: `borderPx`, `cornerPx`, `shadowPx` (screen pixels, already
  sized for the UI scale), `border`, `band`, `shadow`, `background` (each `{ r, g, b, a }`, the
  player's colors and opacities for that frame), `heavy`, `window` (it's a window or panel), `lean`,
  `w`, `h` (the frame's size; `nil` when the game keeps it secret) and `frame`.
- `lean = true`: also draw the small icons' thin shells (aura buttons). Off, they keep Daylight's
  edge. Those buttons are the game's and locked in a fight, so their layout only runs outside one.
- Hover and highlight colors (a lit button edge) are Daylight UI's own and go on its pieces: with
  `border` hidden, read `API.Accent()` in your layout if you want them.
- A style whose `layout` errors is said once in chat and Daylight is drawn from then on. With your
  plugin off, frames draw Daylight and the player's pick is kept for when it's back.
- `API.ShellStyles()` lists them, Daylight first: `{ key, label }`.

## Window motions (1.20)

```lua
me.AddWindowMotion("swoop", {
    label = "Swoop",
    open = function(m, t) m:Alpha(t); m:Offset(-40 * (1 - t), 0) end,     -- t: 0 to 1, eased
    close = function(m, t) m:Alpha(1 - t); m:Offset(0, -12 * t) end,
})
```

Your motion joins Glide in the Window motion menu on Look › Appearance · Motion (shown once a plugin
adds one). Picked, it moves Daylight UI's windows as they open and close, every frame of the move:
`t` runs from 0 to 1 over Daylight UI's own times, so every window keeps one rhythm. `m:Alpha(a)` (0 to
1) and `m:Offset(dx, dy)` (pixels from the window's spot, up to 200) are all you set; the window ends
at full alpha on its own spot. Leave out `open` or `close` and that way is a plain fade. Windows
that only fade (the bags, the options window) take your alpha but never move: moving them each
frame costs frame rate. Motion effects off still snaps everything. A motion that errors is said
once and windows glide again. `API.WindowMotions()` lists them, Glide first.

## Bar animations of your own (1.32)

```lua
me.AddBarMotion("pulse", {
    label = "Pulse",
    build = function(m)                         -- once per bar, the first time it's picked
        m.glow = m:Layer(nil, "ADD")            -- a layer over the whole fill
        m.hit = m:Layer(nil, "ADD")
        m.hit:SetAlpha(0)
        local loop = m:Loop()
        loop:SetLooping("BOUNCE")               -- there and back
        m.fade = loop:CreateAnimation("Alpha")
        m.fade:SetTarget(m.glow)
        m.fade:SetDuration(1.5)
    end,
    paint = function(m, lo, hi, strength)       -- the colors to use now
        m.glow:SetVertexColor(hi[1], hi[2], hi[3])
        m.fade:SetFromAlpha(0)
        m.fade:SetToAlpha(0.5 * strength)
        m.hit:SetVertexColor(1, 1, 1)
    end,
    react = function(m, heal, size)             -- a hit (heal = false) or a heal
        m:Flash(m.hit, (heal and 0.6 or 0.3) * size)
    end,
})
```

Your animation joins Flow, Tide and the rest in every Bar animation menu (unit frames, cast bars,
nameplates, the Cooldown Manager's bars...) as "Pulse (YourPlugin)", with the player's speed,
strength, colors and flip settings. `API.BarMotion` takes it for bars of your own as
`"YourPlugin:pulse"`. Nobody wears it until they pick it. `label`, `build` and `paint` are needed,
the rest isn't:

- `build(m)` makes your pieces, with the calls below. Keep them on `m`, under names of your own.
- `layout(m)` runs after a bar changes size or direction. `m.width` and `m.height` (the bar's) and
  `m.left` (`true` when the moving end is on the left) are up to date, and `m.kind` says what the bar
  shows (`"health"`, `"power"`, `"cast"`...).
- `paint(m, lo, hi, strength)` runs when the colors or settings change. `lo` and `hi` are
  `{ r, g, b }`, `strength` 0 to 1.
- `react(m, heal, size)` runs on health bars when the unit is hit or healed, unless the player
  turned reactions off. `size` is their Reaction size. The game keeps the amount secret.
- `flow = true` keeps Flow's rolling colors under yours.

What `m` can do:

- `m:Layer(file, blend)`: a texture lying exactly over the fill, cut to its angled edge (plain white
  without a `file`). It grows with the fill, so don't anchor or size it.
- `m:Tip(span, file, blend)`: a light riding the fill's moving end, `span` bar heights wide (4 when
  left out). Draw its art for a bar filling right: it's mirrored on one filling left. A `FlipBook`
  can't be mirrored that way, so give it a second sheet when `m.left` is `true`.
- `m:Loop()`: a repeating animation group for the game's own animations (`Alpha`, `FlipBook`), each
  with `SetTarget` on one of your layers. Daylight UI starts it, stops it and runs it at the player's
  speed.
- `m:Flash(layer, peak)`: lights a layer to `peak` and fades it away. Start that layer at alpha 0.

Later layers lie over earlier ones: six deep, or three with `flow`. Let the loops do the moving: an
`OnUpdate` on every health bar in a raid costs frame rate. The bar's value is secret in a fight, so
there's no call for it: layers and tips follow the fill by themselves. Upright bars stay still, and
so does everything with Motion effects off. An animation that errors is said once and its bars stand
still. The player's pick is kept, then and while your addon is off. Call `AddBarMotion` again with
the same key to change it.

## Accents (1.20)

```lua
me.AddAccent("synth", { label = "Synth", stops = { { 1, 0, 0.8 }, { 0, 0.9, 1 } } })
```

Your accent joins the Accent color menu (Look › Appearance · Color) as `"YourPlugin:synth"`. Two
to five colors make a gradient, drawn wherever the custom gradient is (lists, borders with
Gradient window borders on, text along it); one color is a plain accent. Call it again with new
colors to change them: everything repaints once, after any fight. It isn't for animation: a
repaint every frame would make the whole UI lag. With your plugin off, the default accent shows and
the pick is kept. `API.Accents()` lists every choice.

## Sound sets (1.20)

```lua
me.AddSoundSet("synth", { label = "Synth", sounds = {
    open = "Interface\\AddOns\\MyPlugin\\open.ogg", close = 567890, click = "lsm:Synth Click" } })
```

Your set joins each menu on Look › Appearance · Sound (Windows open & close, Menu & tab clicks...) beside
Soft. Picked, its sounds play in place of Daylight UI's soft ones, and the game's own stay muted as
with Soft. `sounds`: any of `open`, `close`, `click`, `toggle`, `dismiss`, `snap`, `spend`,
`refund`, `apply`, `done`, `gone`, each a file path, a file id, or `"lsm:<name>"` from
LibSharedMedia. One you leave out (or a shared one that isn't there) plays Daylight UI's.
`API.SoundSets()` lists them.

## Themes (1.21)

```lua
me.AddTheme("neon", {
    label = "Neon",
    desc = "Thin glowing borders and a synth accent.",       -- the card's tooltip
    preview = "Interface\\AddOns\\MyPlugin\\neon-card.tga", -- optional: a picture for the card
    settings = {
        accent = "MyPlugin:synth", shellStyle = "MyPlugin:glow", windowMotion = "MyPlugin:swoop",
        font = "barlow", barTexture = "glass", borderPx = 1, cornerPx = 10, shadowPx = 8, heavyBorder = false,
        soundKinds = { windows = "MyPlugin:synth", clicks = "MyPlugin:synth" },
    },
})
```

Your theme is a card in the Themes row on Look › Appearance, after Daylight's own (the row shows once
a plugin adds a theme). The card draws your look in small: a bar in the theme's accent, a power line
and a window, each with its border sizes and shell style. Give `preview` to show a picture instead.

What happens when a player clicks your card: Daylight UI first asks them "Use the Neon look?". If
they say yes, it copies your theme's settings into their own settings, one time. After that those
are ordinary settings again: the player can change any of them in the options, and your theme never
changes them back.

A card gets the picked outline and tick while the player's settings still match it. Once they
change one of those settings, no card shows as picked. The Daylight card works the same way, but
puts those settings back to how Daylight UI ships them.

`settings` are General's look settings, under their own names: `accent`, `accentColor`,
`accentGradient`, `font`, `gameText`, `textOutline`, `textShadow`, `barTexture`, `barBack`,
`windowBar`, `windowBack`, `shellStyle`, `windowMotion`, `buttonGlow`, `soundKinds` (by kind:
`windows`, `clicks`, `toggles`, `snaps`, `confirms`), and the border and shadow ones: `heavyBorder`,
`gradientBorder`, `borderPx`, `cornerPx`, `borderAlpha`, `shadowPx`, `shadowAlpha`, `windowAlpha`,
`windowTint`, `windowTintColor`, `borderColor`, `borderCustom`, `shadowColor`, `shadowCustom`, and
the border glow's: `glow`, `glowColor`, `glowCustom`, `glowCustom2`, `glowPx`, `glowAlpha`,
`glowBlend`, `glowShadow`, `glowCore`, `glowTight`.
Anything else (a frame's spot, a module switch, a gameplay setting) is left out with one chat line,
and so is a value of the wrong kind or a font Daylight UI doesn't know. Name your own shell style,
motion, accent and sound set by their full key (`"MyPlugin:glow"`); with your plugin off they draw
Daylight's own.

| Call | What it does |
|---|---|
| `API.Themes()` | Every theme, Daylight first: `{ key, label, owner }`. |
| `API.ApplyTheme(key)` | Applies one at once (`"daylight"` for Daylight's own); Daylight UI repaints once, after any fight. Ask the player first, as the Themes row does. `false` for an unknown key. |

## Chat (1.7)

```lua
me.FormatChat(function(text, info)
    if info.kind == "guild" and info.sender == "Bob" then return "|cffffd100*|r " .. text end
end)
local link = me.ChatLink("fish:42", "Show fish")   -- "[Show fish]" in the accent
me.OnChatLink(function(data) MyAddon:Show(data) end)
```

Daylight UI's chat box only (the Chat module in Daylight style). Your function gets each line after
Daylight UI's own touches: return a new text, `false` to leave it out, or nothing to keep it. `info`
has `event`, `kind`, `sender`, `guid`, `body` (what they typed), `channel` and `line`. Lines the game
keeps secret never reach you. A click on a link made by `me.ChatLink` calls your `OnChatLink`.

## Icon rows (1.28)

```lua
local me = DaylightUI.API.For("Neon")
local hidden = me.HideIcon("chat", "copy")           -- the Copy icon leaves the chat header
local moved = me.MoveIcon("chat", "options", 1)      -- the gear goes leftmost
local art = me.SetIcon("chat", "lock", {
    icon = function(file)                            -- "ui-lock.png" or "ui-unlock.png"
        return "Interface\\AddOns\\Neon\\" .. (file == "ui-lock.png" and "shut.tga" or "open.tga")
    end,
    tip = "Lock",                                    -- its name
    desc = "Neon keeps the chat where it is.",       -- the line under it
})
DaylightUI.API.Off(hidden)                           -- back as it was
```

The small icon buttons along Daylight UI's windows sit in rows, and a plugin can hide one, give it
another place in its row, or give it another picture and words. `API.IconRows()` lists the rows that
exist right now; `API.Icons(row)` lists a row's icons left to right, each `{ key, shown, heldBy }`
(`shown`: it is in the row now; `heldBy`: the plugin that hides, moves or changes it).

| Row | Where | Icons, left to right |
|---|---|---|
| `"chat"` | the chat's header | `whispers`, `voice`, `menu`, `copy`, `lock`, `options` |
| `"chatside"` | the second chat panel's header | `copy`, `lock`, `options` |
| `"meter"` | every damage meter window's header | `report`, `reset`, `new`, `options` |
| `"bags"` | the bag's tool row | `feedPet`, `pickLock`, `comprehend`, `disenchant`, `view`, `slots`, `sort` |
| `"bank"` | the bank's tool row | `view`, `slots`, `stack`, `deposit`, `sort` |
| `"viewer"` | the bank and alts viewer's tool row | `view`, `chars` |
| a window's name | its header, left of the X (`"DaylightUIGuild"`, `"DaylightUILfg"`, `"DaylightUIInspect"`, `"DaylightUICharacter"`...) | `swap` on every window that has a game twin; `options` (guild, group finder), `voice` (guild), `stats` (inspect) |

- `me.HideIcon(row, key)` takes the icon out and the rest close the gap. It wins over the player's
  own switch for that icon while you hold it, and nothing lets you show one the player switched off.
- `me.MoveIcon(row, key, place)` puts it at that place from the left among the row's icons (1 is
  leftmost; past the end is the end).
- `me.SetIcon(row, key, { icon, tip, desc })` changes its picture, name and tooltip line. `icon` is a
  texture path, one of Daylight UI's own files (`"ui-copy.png"`), or a function given the icon's own
  file, for icons with two states (the chat's padlock). `tip` and `desc` are text or a function.
  Called again, what you leave out goes back to Daylight UI's.
- Each call returns a handle for `API.Off`, or nil when another plugin already holds that icon for
  the same thing (one line in chat names both). Calling again from the same plugin replaces what it
  held.
- The click stays Daylight UI's: on some icons it is the game's own button lying over the icon (the
  chat menu, the bags' spell buttons). To put an action somewhere else, hide its icon and make your
  own with `API.IconButton` and, for the chat, `API.ChatAction(key)` (the chat menu:
  `me.ChatMenuButton(frame)`).
- A hold may come before its row does: a window not opened yet, a meter window added later and the
  second chat panel take it when they're made.

## Quest menu rows (1.11)

```lua
me.AddQuestMenu("route", {
    label = "Route to this quest",            -- or function(quest) return "..." end
    show = function(quest) return MyAddon.CanRoute(quest.questID) end,   -- optional
    onClick = function(quest) MyAddon.Route(quest.questID) end,
})
```

Your row shows in the right-click menu of a quest, in the quest tracker and in the quest journal,
just above Stop tracking and Abandon. `quest` has `questID`, `title`, `level`, `zone` and `state`
(`"active"`, `"ready"` or `"failed"`). `show` returning `false` leaves the row out for that quest; a
`label` function returning nothing does too. The menu is asked fresh each time it opens.
`me.RemoveQuestMenu(key)` takes the row away. An error in your functions leaves your row out and
the rest of the menu keeps working.

## Quest title slots (1.22)

```lua
local marks = {}
me.AddQuestSlot("voiced", {
    width = 16,                                                          -- 0 to 64 pixels
    show = function(quest) return MyAddon:HasVoice(quest.questID) end,   -- optional
    draw = function(slot, quest)
        local b = marks[slot]
        if not b then
            b = API.IconButton(slot, "ui-play.png", "Play", function() MyAddon:Play(b.questID) end, 16)
            b:SetPoint("CENTER")
            marks[slot] = b
        end
        b.questID = quest.questID
    end,
})
```

Room of your own at the right end of each quest's title in the quest tracker, the way other addons
put icons on the game's tracker. The title wraps sooner by `width` (plus a 2 pixel gap) so nothing
covers it, and `draw(slot, quest)` gets a plain frame there, `width` wide and as tall as the title's
first line, after every layout of the tracker. `quest` has `questID`, `title`, `level`, `zone` and
`state`, like the quest menu rows'. `show` returning `false` leaves that quest's title its full width
and your slot hidden. Several plugins' slots sit side by side, the first added furthest right, left of
Daylight UI's own marks (Spoken's Play button, the party count).

- Slots are reused as quests come and go: make your pieces once per slot, and set everything from
  `quest` on each call. A slot hides with its row.
- Keep `show` and `draw` cheap: they run for every quest on every layout. An error is said once,
  and that slot stays hidden while the tracker carries on.
- The tracker's rows move in a fight, so put nothing secure (a cast button) on a slot.
- `me.RefreshQuestSlots()` lays the tracker out again when your own state changes (a voice pack
  loaded), so every `draw` runs. `me.RemoveQuestSlot(key)` takes it away and gives the titles their
  room back. Calling `AddQuestSlot` again with the same key replaces it.
- With the quest tracker off (or another tracker in its place) nothing runs.

## Class icons (1.28)

```lua
local me = DaylightUI.API.For("MyPortraits")
local dir = "Interface\\AddOns\\MyPortraits\\Media\\"
me.AddClassIcons("cats", {
    label = "Cats",
    group = "Pets",                                          -- optional: a heading of its own
    icons = {
        WARRIOR = dir .. "warrior.png",
        MAGE = { dir .. "sheet.png", 0.25, 0.5, 0, 0.25 },   -- one on a sheet: left, right, top, bottom
        -- PALADIN, HUNTER, ROGUE, PRIEST, SHAMAN, WARLOCK, DRUID
    },
})
```

Your set joins the gallery at Unit frames › Portrait Icons, under your plugin's title. The
player wears it whole, or takes any of its icons for one class and mixes the rest from other sets.
A class you leave out shows Daylight UI's own icon.

Add as many sets as you like, each with its own key. They sit together under your plugin's title;
give some the same `group` and those get their own heading there ("MyPortraits · Pets").
`me.AddNpcPortraits` takes `group` too.

### A picture per spec (1.33)

```lua
me.AddClassIcons("cats", {
    label = "Cats",
    icons = { WARRIOR = dir .. "warrior.png" },               -- shown while a player's spec isn't known
    specs = {
        [71] = dir .. "arms.png",
        [72] = { dir .. "specs.png", 0.25, 0.5, 0, 0.25 },   -- one on a sheet, as in icons
        [73] = dir .. "warrior-protection.png",
    },
})
```

With `specs`, your set also stands with the spec icons at Unit frames › Portrait Icons (Everyone
shows: Spec), and Daylight UI finds out each player's spec for you. The icons show on portraits and
wherever else Daylight UI draws a player's icon. Pictures go by spec id, the same in both games.
Forever has no specs, so a player's talent tree with the most points stands for one:

| Class | Spec ids |
|---|---|
| Death Knight (retail) | 250 Blood, 251 Frost, 252 Unholy |
| Demon Hunter (retail) | 577 Havoc, 581 Vengeance, 1480 Devourer |
| Druid | 102 Balance, 103 Feral, 104 Guardian, 105 Restoration |
| Evoker (retail) | 1467 Devastation, 1468 Preservation, 1473 Augmentation |
| Hunter | 253 Beast Mastery, 254 Marksmanship, 255 Survival |
| Mage | 62 Arcane, 63 Fire, 64 Frost |
| Monk (retail) | 268 Brewmaster, 269 Windwalker, 270 Mistweaver |
| Paladin | 65 Holy, 66 Protection, 70 Retribution |
| Priest | 256 Discipline, 257 Holy, 258 Shadow |
| Rogue | 259 Assassination, 260 Outlaw (Combat on Forever), 261 Subtlety |
| Shaman | 262 Elemental, 263 Enhancement, 264 Restoration |
| Warlock | 265 Affliction, 266 Demonology, 267 Destruction |
| Warrior | 71 Arms, 72 Fury, 73 Protection |

Forever's Feral covers cat and bear. A picture for 104 is offered there as Feral's second one, Bear.

A spec you leave out shows your icon for its class, or Daylight UI's own spec icon when you have
none. A player whose spec isn't known shows the class icon. A set can have `icons`, `specs` or both:
with `specs` alone it stands only with the spec icons. An older Daylight UI ignores `specs`, and
refuses a set without `icons`.

### Both

Returns `true`, or `false` with a line in chat when the key, the label or every picture is missing.
The set's key is saved as `"<your plugin>:<key>"`, and as `"spec:<your plugin>:<key>"` where its spec
pictures are worn. With your plugin off, whoever picked it sees
Daylight UI's icons until it's back. Register it when your addon loads; called again with the same
key, it updates the set. Every picture is a power of two on each side.

Plugins for an older Daylight UI can keep adding to its internal icon lists: those sets join the
gallery too.

## NPC portraits (1.27)

```lua
local dir = "Interface\\AddOns\\MyPortraits\\Media\\"
me.AddNpcPortraits("cats", {
    label = "Cats",
    friendly = dir .. "friendly.png",      -- every NPC you can't attack
    foes = dir .. "foes.png",              -- a 4 x 4 sheet: cell N is creature type ID N
    foesMirror = dir .. "foes-flip.png",   -- optional: the same sheet flipped left to right
    size = 256,                            -- one cell's width and height in pixels
})
```

Your set joins the gallery at Unit frames › Portrait Icons, on its NPCs page, under your
plugin's title. Picked, every NPC (and pet) on a frame whose Portrait is set to Icon
shows your pictures; a frame set to 2D or 3D keeps its face or model: `friendly` for
anything the player can't attack, and the cell of `foes` for its creature type
(`UnitCreatureType`'s second return; 1 Beast, 2 Dragonkin, 3 Demon, 4 Elemental, 5 Giant, 6 Undead,
7 Humanoid, 8 Critter, 9 Mechanical, 10 Not specified, 11 Totem...). Cells past 16, or no type, use
cell 10, so draw a plain foe there. The game picks the cell itself, so a type it keeps secret
(battlegrounds, restricted maps) still draws. Players keep their class icons.

`foesMirror` is drawn for a portrait at a frame's right end (the target), so the picture faces its
bar; a sprite cell can't be flipped after, so without it the right end shows `foes` unflipped. The
friendly picture is flipped there for you. Every picture is a power of two on each side.

The set's key is saved as `"<your plugin>:<key>"`. With your plugin off, frames that picked it
show Daylight UI's icons until it's back. Register it when your addon loads; called again with the
same key, it updates the set.

## Glow styles (1.9)

```lua
me.AddGlowStyle("pulse", {
    label = "Pulse",
    lap = 2,  -- seconds a turn
    draw = function(g, at, lo, hi, size)
        g:Light(at, size, hi, 1)                -- a light a share of the way round
        g:Trail(at, 0.3, 0.8, lo, hi)           -- its tail, fading behind it
        g:Edge(1, 0, 1, 0.3 * at, 0.3 * at, lo, hi)  -- the whole top edge, brightening
    end,
})
```

Your style joins Daylight UI's five in every glow menu: the main window buttons (General), the
target nameplate's outline light (Nameplates › Target) and each Cooldown Manager spell's glow style
(its card's Look tab). Its key
in those menus and in `API.GlowStyles` is `"YourPlugin:pulse"`.

`draw` runs every frame while your glow shows. `at` goes from 0 to 1 through each turn; `lo` and `hi`
are the two ends of the player's accent (or the color the glow was given), `size` a light's size for
what it's on. Lay it out with three helpers, each taking places as a share of the way round,
clockwise from the top-left corner, so your style fits a button, a plate or an icon alike:

- `g:Light(at, size, color, alpha)`: a soft light.
- `g:Trail(at, length, alpha, tailColor, headColor)`: a strip ending at `at` and reaching back
  `length` of the way round, round the corners, fading to nothing at its far end.
- `g:Edge(side, from, to, alphaFrom, alphaTo, colorFrom, colorTo)`: a strip along one side (1 top,
  2 right, 3 bottom, 4 left) from `from` to `to` of it.

Alphas are 0 to 1: Daylight UI eases the whole glow in and out on top of them. `g.width` and
`g.height` say how big the edge is. A style whose `draw` errors is drawn as Circling from then on,
with the error said once. Call `AddGlowStyle` again with the same key to change it.

## Fitting in around Daylight UI (1.7)

| Call | What it does |
|---|---|
| `API.GetFrame(name)` | Daylight UI's big frames by a fixed name, to dock to or stay clear of: `"infopanel"`, `"minimap"`, `"meter"`, `"threat"`, `"databar"`, `"chat"`, `"questtracker"`, `"bags"`, `"bank"`, `"afk"`, `"npc"`, since 1.13 `"rolls"` (the loot roll cards' holder), since 1.16 `"procs"` (the area round the character the proc flares hang in), and since 1.17 `"reminders"` (the missing-buffs row), and since 1.23 `"buffs"`, `"debuffs"` (the buff and debuff rows' holders), `"zonetitle"`, `"campfire"` and `"chattabs"` (the strip along the top of the chat its tabs sit in) (`API.FRAME_NAMES`). `nil` while that part is off or not made yet. |
| `API.GetMoverFrame(key)` | The frame placed under a mover key: `"unitframes.player"`, `"actionbars.main"`, `"infopanel"`, yours `"plugin.<name>.<key>"`. |
| `API.IsUnlocked()` | Unlock mode is on. |
| `me.IsPreviewing(key)` | Your part should show its sample now: unlock mode, or test mode with its test part ticked. |
| `me.SuspendMover(key, true)` | Daylight UI stops placing your mover while you dock it to something; `false` gives it back. |
| `me.SetMoverScale(key, scale)` (1.25) | Your mover's own size, as the mouse wheel over its handle sets it: 0.5 to 2, in steps of 0.05, on top of the player's master Scale. Only your own movers. |
| `me.ResetMover(key)` (1.25) | Your mover back on its default spot, its own size and pinned corner gone, as its Reset in unlock mode. |
| `me.SaveMover(key)` (1.25) | You resized your frame: its spot is saved where it stands now, so the corner the player pinned stays put after a `/reload`. On its default spot there's nothing to save. |
| `API.MotionOn()` | The player lets Daylight UI animate. |
| `API.Media(file)` | A file in Daylight UI's media folder, used where it is. |
| `API.IsAfkScreen()` | The AFK screen is up. Events `AfkScreenShown`, `AfkScreenHidden`. |
| `me.Override(scope, path, value)` | One of Daylight UI's settings changed for a while (hide the fishing water while your mode runs). Never saved: `API.Off(handle)`, logging out or the player changing it puts theirs back. One plugin per setting. Since 1.23: `me.Override(scope, { [path] = value, ... })` holds many with one handle and one redraw; values may be tables (colors); called before login or before the module is up, it waits and goes in before the module draws anything; a crash can't leave your value in the player's profile (it's put back at their next login); the setting's row in the options says your plugin holds it. |
| `me.OwnFonts(font, ...)` (1.26) | Your own named font objects (or their global names), left alone by the "Use this font for the game's text" option, which otherwise gives Daylight UI's font to every named font there is at login. Named after that pass ran, they get back what they had. Returns how many were fonts. |
| `me.FilterShop(fn(item))` | Return `false` to leave an item off the vendor window's shelf (`item.index`, `name`, `link`...). `API.RefreshShop()` fills it again. |

A tooltip addon needs nothing from Daylight UI: plain `GameTooltip:AddLine` and `AddDoubleLine`
keep working in both looks. On the Rich card your lines go in their own area at the bottom, in its
words: your left text soft white, the right white, a gray tan, money (text or `SetTooltipMoney`) as
Daylight UI's coins, inline icons cropped. To pick the pieces yourself, see [Tooltips](#tooltips-17-112).

Event `FramePlaced(key)`: a frame was put on its spot by its mover (a profile, a move). Follow a
frame here instead of hooking its `SetPoint`.

## Auction House prices (1.15)

`DaylightUI.AuctionPrices` is what the Auction House module knows, published for addons that
price things: a profession planner, a spreadsheet, a shopping list.

| Call | What it gives |
|---|---|
| `AuctionPrices.Item(id)` | `price, seenAt`: what one sells for, and when it was seen. The price is the newest sighting's lowest buyout while it is fresh (12 hours), the usual market value after that |
| `AuctionPrices.Offer(id)` | `price, seenAt, quantity`: the same sighting, and how many were for sale |
| `AuctionPrices.ScannedAt()` | When anything was last seen at the Auction House, nil before the first scan |
| `AuctionPrices.Vendor(id)` | What a merchant sells one for, as last seen at one |
| `AuctionPrices.Soulbound(id)` | `true` for an item that can never be sold |
| `AuctionPrices.CUT` | The house's share of a sale: `0.05` |
| `AuctionPrices.Shown(id)` (1.18) | `price, seenAt, on`: what the item tooltip's Auction line shows (the newest sighting's lowest buyout, however old), when it was seen, and whether the player has the price lines switched on. `on` answers even for an item never seen |
| `AuctionPrices.Last(id)` (1.18) | `price, quantity, seenAt`: what the Auction House answered when the item was last searched this visit. Nil when it wasn't, and after the Auction House closes |
| `AuctionPrices.Request(ids, fn)` (1.18) | Searches the Auction House for each item (one ID or a list), behind the player's own searches. `fn(id, price, quantity, reason)` runs once per item; `price` is nil with a reason when none came (`"closed"`, `"timeout"`, `"uncached"`). Returns `false, "closed"` while the Auction House is shut |
| `AuctionPrices.Ago(at)` | A time one of these calls gave, as a few words in the player's language: `"12 min"`, `"2 h"`, `"3 days"` |

Each call answers `nil` for an item never seen, and none of them makes a table to read
(`Offer` returns three numbers). `DaylightUI.On("AuctionPricesChanged", fn)` says when a
number moved, after a scan, a search or a browse.

The table is absent while the Auction House module is off, and while DaylightMogul owns the
Auction House: check once and stay quiet without it, the way a profession's profit display
does.

## Proc Alerts (1.16)

Proc Alerts lights a painted flare around the character when a proc is ready. These calls let you
read and follow them, and show alerts of your own in the same flares.

| Call | What it does |
|---|---|
| `API.ProcAlerts()` | The procs this character can be alerted to: its class's, then the gear ones. A fresh list of `{ key, name, spellID, itemID, design, enabled, drawnBy }`. `name` is in the player's language; `design` is the flare the player picked; `drawnBy` is `"daylight"`, or `"game"` for a buff the client shows by itself (Daylight UI never sees when one of those comes, so it has no state and no events). |
| `API.ProcState(key)` | A flare that's up right now: `{ key, stacks, left, dur, test }`. `left` and `dur` are seconds (`nil` for a proc with no timer), `test` is `true` for a flare shown by the options, test mode or `TestProcAlert`. `nil` when it isn't up. |
| `API.TestProcAlert(key, seconds)` | Shows a proc's flare for `seconds` (10 by default), like the options' Show button: no sound and no events. `false` for an unknown key. |
| `me.WatchProc(key, handlers)` | One proc's moments in one call: `shown`, `renewed` (each gets key, stacks), `hidden` (key), and `changed(state)`, called once at once with `API.ProcState`'s table (or `nil`) and again after each moment. Returns a handle for `API.Off`, or `nil` for an unknown moment. |
| `me.AddProcAlert(key, spec)` | An alert of your own. `spec`: `name`, `design` (one of the twelve: `"wings"`, `"talons"`, `"pillars"`, `"shards"`, `"flames"`, `"bolt"`, `"comet"`, `"crown"`, `"sigil"`, `"sun"`, `"ring"`, `"wave"`; `"sun"` by default), `anim` (`"strike"`, `"breathe"`, `"pulse"`, `"impact"`, `"flash"`, `"still"`; `"pulse"` by default), `stacks` (the most it can have: fewer show dimmer), `sound` (a sound file id, or `"none"`). Calling it again changes the look. Everyone else sees its key as `"<your plugin>:<key>"`. `false` for a design or animation that doesn't exist. |
| `me.ShowProcAlert(key, info)` | Shows your alert, or updates it when it's up. `info`: `left` and `dur` (seconds: the flare shortens as time runs out), `stacks`. It plays its sound once as it lands. You decide when it goes: Daylight UI never hides it, except when the player turns Proc Alerts off. |
| `me.HideProcAlert(key)` | Takes your alert away. `true` when it was up. |

Events: `ProcShown` and `ProcRenewed` (key, stacks: renewed means its time started over or its
stacks changed) and `ProcHidden` (key), for every flare Daylight UI shows for a real proc and for
plugins' alerts; never for a test flare, and never when the player only changes a flare's look
while it's up.

The flares are Daylight UI's own: they're placed in lanes so two never overlap, colored by the
player's settings, and pooled (a frame is reused for another proc), so there's no flare frame to
hold on to. To sit beside them, use `API.GetFrame("procs")`, the area they hang in. Every call
answers `nil` or `false` while Proc Alerts is off, and its answers are plain values, safe in a fight.

```lua
local me = API.For("MyPlugin")
me.AddProcAlert("lust", { name = "Bloodlust", design = "crown", anim = "flash" })
me.On("ProcShown", function(key) print(key, "is up") end)
-- When your own trigger fires:
me.ShowProcAlert("lust", { left = 40, dur = 40 })
```

## XP orbs (1.17)

When the player gains experience, Daylight UI's XP orbs bloom where it came from (the mob, the talk
window's Complete button, the zone name) and fly into the experience bar, which fills as they land.
These let you follow them and fly orbs of your own.

| Call | What it does |
|---|---|
| `API.XPOrbs()` | The player's orb settings: `{ on, size, flight, color }`. `on` is `false` while XP gain effects or Motion effects are off, or the XP Orbs addon is loaded (Daylight UI stands aside for it). `size` is a scale (1 = normal), `flight` the seconds each orb flies, `color` one of `"bar"` (the experience bar's own colors), `"accent"`, `"daylight"`, `"gradient"` (the class gradient), `"class"`, `"custom"`. `nil` while the info panel is off. |
| `me.ShowXPOrbs(x, y, count)` | A burst of `count` orbs (12 by default, at most 30) from `x, y` into the experience bar, in the player's size, speed and color. `x, y` are UIParent units from its bottom-left (a cursor spot is `GetCursorPosition()` divided by `UIParent:GetEffectiveScale()`). It only looks: the bar keeps its value and no event fires. `false` while the orbs are off or the bar isn't on screen. |

Events: `XPGained` (amount, kind, x, y, known) once Daylight UI knows what a gain was: `kind` is
`"kill"`, `"quest"`, `"explore"` or `"other"`, and `x, y` is where its orbs bloom; `known` is
`false` when that's a default spot (nameplates can't be measured, so a mob's place is where the
cursor last was over it, and a mob never hovered blooms near the middle of the screen).
`XPOrbsLanded` (amount) as a gain's last orb lands and the bar shows it. Both fire only while the
orbs are on, never for a plugin's own burst, and carry plain values, safe in a fight.

```lua
local me = API.For("MyPlugin")
me.On("XPGained", function(amount, kind) if kind == "quest" then print("Quest XP:", amount) end end)
-- A burst from the cursor, when your own reward happens:
local x, y = GetCursorPosition()
local s = UIParent:GetEffectiveScale()
me.ShowXPOrbs(x / s, y / s, 10)
```

## Whole-UI plugins (1.23)

For a plugin that redraws big parts of Daylight UI (a HUD, a chat look, a theme suite).

A complete example to copy from is in Daylight UI's repository, `examples/StarterPlugin`: its own
XP bar standing in for Daylight UI's, a frame style, a theme and a setup guide, in one short file.

**Stand in for a piece.** `local h = me.StandIn(what)` says your plugin draws that piece itself:
Daylight UI's turns off for as long as you hold it, and the game's own (which normally comes back
whenever Daylight UI's is off) stays hidden too. `what` is `"player"`, `"target"`,
`"targettarget"`, `"pet"`, `"focus"`, `"focustarget"`, `"party"`, `"playerCastbar"`, `"swing"`, or
`"campfireCount"` (the seconds over the campfire), and since 1.26 `"chat"` (below). `API.Off(h)` gives it back. Call it as your
addon loads: the game's frames are only hidden while Daylight UI's frames are built. One plugin
per piece.

Since 1.24 also `"pettarget"`, `"raid"`, `"targetCastbar"`, `"buffs"`, `"debuffs"` (each bar on its own, the
weapon enchants with the buffs), `"xpbar"` and `"combattext"`; `API.STAND_INS` lists them all. The
buff and debuff bars step aside once a fight and the client's restrictions are over (their icons
are locked until then).

Since 1.25 also `"meter"`, every damage meter and fight summary window (the panel's and the
player's own, windows they add later too), `"meter:<id>"` for one of them (`id` as
`API.MeterWindows` gives it), and `"threat"`, the threat meter beside the panel. A window the
player removes while you hold it stays removed.

**Hide one of the game's frames (1.24).** `local h = me.HideGameFrame(frame)` (the frame or its
name) puts a game frame your plugin replaces out of sight, the way Daylight UI hides the game's
own: under a hidden parent, never a hook on its methods. A protected frame waits for the fight to
end, both ways. It's hidden again if the game moves it back as the world loads. `API.Off(h)` gives
it back where it was. Not for Daylight UI's own frames (they have switches, or `StandIn`), and one
plugin per frame.

**How long each plugin takes (1.24).** `/dui plugintime [seconds]` (30 by default) times every
plugin while the player plays, then prints each one: the client's own measure of its time a frame,
and the calls Daylight UI makes into it (settings reacting, event handlers, Paint, rows on Daylight
UI's pages) with the slowest. Nothing is timed between runs.

**Chat tabs.**

| Call | What it does |
|---|---|
| `API.ChatTabs()` | Every tab in order: `{ index, name, unread, picked, side, combat }`. Empty while the chat is off or in its Classic look. |
| `API.SelectChatTab(index)` | Opens a tab, as a click does. |
| `me.HideChatTabs(true)` | The tabs leave the row; the strip keeps its room (`API.GetFrame("chattabs")`) so yours can sit there, and the header icons stay. `false` brings them back. One plugin at a time. |
| Event `ChatTabsChanged` | A tab was picked, added, moved, or its unread count changed. |

**A chat you draw whole (1.26).** `local h = me.StandIn("chat")`: Daylight UI's chat panels, tab
rows, header icons and the typing box's look step aside; its lines, filters, history, links,
time stamps, fades, tabs and whispers keep running for you to draw. `API.Off(h)` gives it back.
A stand-in taken in a fight steps aside when it ends. Daylight UI's chat box only: with the chat
off or in its Classic look the calls below return `false` (or `nil`) and the game's chat shows
as always.

| Call | What it does |
|---|---|
| `API.ChatLines(pane)` | The message frame of `"main"` (the corner panel) or `"side"` (the second panel), to place and size where you like; Daylight UI leaves it there while you stand in. Links, time stamps, line fades, the scroll bar and the "Newest" pill live on it. One frame a panel: picking a tab refills it, so move it on `ChatTabsChanged` if each tab has its own spot. |
| `API.SelectChatTab(index)` | Opens a tab and makes it where you talk, as a click does. |
| `API.RenameChatTab(index, name)` | `true` once renamed. |
| `API.AddChatTab(combat, side)` | A new tab at the end, its index: `combat` for the combat log's (one at most), `side` on the second panel. Open its channels next, as Daylight UI does. |
| `API.RemoveChatTab(index)` | `false` for the corner panel's last tab: it's where you type. |
| `API.MoveChatTab(from, to)` | Moves a tab along the list; the others close up. |
| `API.SetChatTabSide(index, on)` | To the second panel (`true`) or back to the corner one. |
| `API.ShowChatChannels(index)` | Daylight UI's window of switches for what a tab shows. |
| `API.ChatAction(name)` | The header icons: `"whispers"` (the whispers window), `"voice"` (the game's voice and channels window), `"copy"`, `"lock"` (flips it; read it with `API.GetSetting("Chat", "locked")`), `"options"`. |
| `API.ChatWhispersUnread()` | Unread whisper lines, the number on Daylight UI's bubble. |
| `me.ChatMenuButton(frame)` | The game's chat menu (say, yell, language, emotes) as an unseen button over your icon. Not a call: the language lives on the game's typing box, and the game's own click keeps what you send untainted. `API.Off(h)` gives it back. One plugin at a time. |
| `me.ChatInput(frame)` | The game's typing box over your frame, sized to it, as over Daylight UI's footer. It shows while typing. `API.Off(h)` gives it back. One plugin at a time. |
| `API.ChatChannel()` | Where the box talks: `{ type, target, color = { r, g, b } }` (`"GUILD"`, a channel with its number as `target`). `nil` while the game keeps it secret (a whisper in a dungeon fight). |
| Event `ChatUnreadChanged` | A tab's unread count changed. |
| Event `ChatChannelChanged` | The typing box talks somewhere else (a channel switch while typing, or a tab picked). |
| Event `ChatWhispersChanged` | The unread whisper count changed. |

**The campfire.** Events `CampfireShown` (isPreview) and `CampfireHidden` (snap).
`API.Campfire()` is `{ state, timeLeft }`: `"idle"`, `"sitting"` or `"resting"`, and the seconds left
of the minute by the fire. `me.HushWithCampfire(true)` sends your fade areas away with the fire,
as the action bars and unit frames go.

**Fade, all at once.** `API.FadeAreas()` lists every fading area, Daylight UI's and plugins':
`{ key, scope, path, float }` (its choices are `API.GetSetting(scope, path .. ".mode")` and so on).
`API.SetFadeAll(field, value)` sets one choice on every area (`"mode"`, `"alpha"`, `"mouseover"`,
`"target"`, `"delay"`), saved as the player's own: only from a control the player uses.

**Your own settings.** `me.Get(module, path)` and `me.Set(module, path, value)` for your own
modules (`RegisterModule` with `plugin = "<your name>"`). `Get` works while your files load,
before login, reading what's saved (or the default once the module is registered): read a choice
that decides how your addon builds itself there.

**Renamed?** `RegisterPlugin(name, { formerly = "OldName" })` (a name or a list): mover spots saved
under the old name are copied to the new one at login, once.

**The options window.** `API.OpenOptions(page, setting)` opens it at a page (`"<Module>.<id>"`, a
Daylight UI page, or `"plugin:<name>"` for your section), scrolled to a setting's row.
`API.RefreshOptions()` redraws the open page; `API.IsOptionsShown()`.

**The setup guide.** Events `SetupShown` and `SetupClosed`, and `API.IsSetupShown()`: wait for
it to close before you show a guide of your own. `me.InstallerSeen()` (1.24) is the version of your
own guide (`me.AddInstaller`) this character went through, 0 for never: a fresh install or an
update.

**Profiles you hand out as text (1.24).** `API.OpenImport()` opens Daylight UI's import box for the
player to paste into. False before login or in a fight.

**Profile packs.** `API.RegisterPack(id, spec)` (the same as `DaylightUI.RegisterPack`) offers
your layout in the setup guide and on the Profiles page. `me.UsePack(profileName)` switches this
character to it, creating it the first time; the player's own profiles stay. It takes a reload,
which Daylight UI asks for. Returns `true`, or `false` and why.

**Bar animations on your bars.** `API.BarMotion(bar, kind, style, unit)` puts Daylight UI's
Flow, Tide, Comet and the rest on your own StatusBar. `kind` = `"health"`, `"power"`, `"cast"` or
`"swing"`; `style` = a key of `API.BarMotions()` (values and order, `"none"` first) or `"none"` to
stop; `unit` lets Tide react to its hits and heals.

**Fonts.** `API.Font()` is the font file the player picked, read when you call it. Register yours with LibSharedMedia (`LSM:Register("font", "My Font", file)`): Daylight
UI offers it everywhere as `"lsm:My Font"`, Override included. `API.ClientFont()` is the client's
own font, which writes every language (Korean, Chinese, Russian): use it where your own font
would show boxes.

## A plugin of your own

The Plugins page lists every plugin with its author and version, a switch to turn it off for that
character (it takes a reload), and one line on what it changes ("Paints cast bars. Adds 1 text.
Hooks 2 functions."). An addon that uses `API.For` without registering is listed under that name,
with a switch when the name is its addon's.

A bigger addon can register as a Daylight UI plugin: it gets its own section in the options window's
rail, under a Plugins heading after Daylight UI's own groups, named by its title with a diamond in
its color, and its settings ride in Daylight UI's profiles.

```lua
DaylightUI:RegisterPlugin("MyAddon", {
    needs = { 1, 1 },
    color = { 0.4, 0.8, 0.6 },                       -- or "66cc99": its diamond in the rail
    icon = "Interface\\AddOns\\MyAddon\\icon.png",   -- optional; the rail doesn't show it now
    short = "Mine",                                  -- optional; the rail doesn't show it now
    blurb = "One line about it.",                    -- optional; the rail doesn't show it now
})
DaylightUI:RegisterModule("MyAddonBars", { plugin = "MyAddon", label = "Bars", defaults = { ... },
    options = { pages = { ... } }, OnEnable = function(self) ... end })
```

Title, author, version and website come from your `.toc` (`Title`, `Author`, `Version`,
`X-Website`) when you leave them out. The Plugins page lists every plugin with its author.

**Naming.** Every plugin's `.toc` Title must read `Your Plugin (DaylightUI Plugin)`, and use the
same name where you upload it (CurseForge, Wago, GitHub). Players can then tell at a glance in the
AddOns list and on download sites what needs Daylight UI.

```
## Title: Raid Notes (DaylightUI Plugin)
## Dependencies: DaylightUI
## Category: DaylightUI Plugins
## Group: RaidNotes
```

Inside Daylight UI the tag is left off (your section already sits under Plugins), so this one
shows as "Raid Notes". An addon that requires Daylight UI (`Dependencies` or `RequiredDeps`) is a
plugin, and without the tag Daylight UI refuses it: it still loads, but `RegisterPlugin`,
`RegisterModule`, `API.For` and `API.On` do nothing for it, and the player gets one line in chat saying
how it should be named. The `DaylightUI_` folder names are Daylight UI's own, and an addon in one is
refused the same way. An addon that only lists Daylight UI in `OptionalDeps` keeps working, and
the Plugins page says when its name doesn't follow the rule.

`Category` puts every plugin under one "DaylightUI Plugins" heading in the game's AddOns list, next
to Daylight UI's own. `Group` is your addon's folder name, spelled exactly. The game only reads
`Category` from an addon at the top of its group, and it may tuck an addon that depends on
DaylightUI under DaylightUI's row on its own (more so when the names look alike), where the
heading is ignored. Naming your own folder keeps your plugin on its own row. The Plugins page
says so when either line is missing.

## The game's rules still apply

Daylight UI runs on the modern client's addon rules, and so does your code:

- **Secret values.** In combat, and under the client's restrictions (boss fights, keystones, PvP
  matches, some maps), health, threat and many other values come back secret. Never compare them,
  do math on them, or use them in an `if`. Pass them whole to setters that take them
  (`FontString:SetText`, `StatusBar:SetValue`, `SetAlpha`...). Check with `issecretvalue(x)`.
- **Protected frames.** Raid, party and unit frames are secure: you can't move, show, hide or
  resize them in combat. `API.Attach`'s holder is a plain child, so drawing on it is fine; don't
  reparent, re-anchor or resize Daylight UI's frames.
- **Paint and events first, internals last.** Paint, the events and the calls on this page keep
  working across updates; Daylight UI's own functions and tables, and anything you hook with
  `me.Hook` or `me.Wrap`, can change in any of them.

## When something goes wrong

- **Nothing happens at all.** Check the folder name, the `.toc` name and the file list in the
  `.toc` all match. Open the AddOns list on the character screen and check your addon is ticked and
  not marked "out of date" (the `## Interface: 16001` line; `## Interface: 16001, 120107` for retail too).
- **A Lua error pops up.** Get [BugSack](https://www.curseforge.com/wow/addons/bugsack) so you can
  see and copy the whole error. Give it to your AI, or read the first line: it names the file and
  line number.
- **"attempt to compare a secret value"** (or do math on one): you used a combat value in an `if`
  or a sum. Pass it straight to `SetText` / `SetValue` instead, or check `issecretvalue(x)` first.
- **"blocked" or "action forbidden" in combat**: something moved, resized, showed or hid a secure
  frame during a fight. Draw on `API.Attach(frame)` and change only your own pieces.
- **"DaylightUI has no event called ..."** in chat: a typo in an event name. The list is under
  "Hear when they change".
- **Your thing is missing from a frame after a `/reload`**: you set it up before the frame was
  made. Use `me.On("FrameMade", ...)`, which also tells you about frames made before you asked.

## Help

Questions or a missing call you need: the [Discord](https://discord.gg/eeSYZDd6ar), or
[open an issue](https://github.com/dayightt/DaylightUI/issues). A call that would help other authors
too is likely to be added in a minor version.
