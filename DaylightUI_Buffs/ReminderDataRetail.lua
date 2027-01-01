-- What the missing-buffs row looks for on retail, in place of ReminderData.lua's
-- lists. The items come from retail's own data (12.1.7.71586).

local _, BL = ...
local DUI = DaylightUI
if not DUI.IS_RETAIL then return end
local L = DUI.L

local Data = BL.ReminderData
local I = "Interface\\Icons\\"

-- Who can use Intellect, and who can use attack power. A hybrid's role settles it
-- (Reminder.lua), and for you your specialization does.
Data.MANA_USERS = { DEMONHUNTER = true, DRUID = true, EVOKER = true, MAGE = true, MONK = true, PALADIN = true,
                    PRIEST = true, SHAMAN = true, WARLOCK = true }
Data.MELEE = { DEATHKNIGHT = true, DEMONHUNTER = true, DRUID = true, HUNTER = true, MONK = true, PALADIN = true,
               ROGUE = true, SHAMAN = true, WARRIOR = true }

-- One cast reaches the whole group, so each is cast on yourself. buffs: the auras
-- it leaves when they aren't the spell itself (one for each class it lands on).
Data.FAMILIES = {
    { key = "fortitude", class = "PRIEST", short = L["Fortitude"], icon = I .. "Spell_Holy_WordFortitude",
      self = true, names = { 21562 }, single = { 21562 }, group = {} },
    { key = "wild", class = "DRUID", short = L["Mark"], icon = I .. "Spell_Nature_Regeneration",
      self = true, names = { 1126 }, single = { 1126 }, group = {} },
    { key = "intellect", class = "MAGE", short = L["Intellect"], icon = I .. "Spell_Holy_MagicalSentry",
      benefit = "mana", self = true, names = { 1459 }, single = { 1459 }, group = {} },
    { key = "shout", class = "WARRIOR", short = L["Shout"], icon = I .. "Ability_Warrior_BattleShout",
      benefit = "melee", self = true, names = { 6673 }, single = { 6673 }, group = {} },
    { key = "skyfury", class = "SHAMAN", short = L["Skyfury@@short"], icon = I .. "Spell_Nature_Cyclone",
      self = true, names = { 462854 }, single = { 462854 }, group = {} },
    { key = "bronze", class = "EVOKER", short = L["Bronze"], icon = I .. "INV_Misc_Head_Dragon_Bronze",
      self = true, names = { 364342 }, single = { 364342 }, group = {},
      buffs = { 381732, 381741, 381746, 381748, 381749, 381750, 381751, 381752, 381753, 381754, 381756, 381757, 381758 } },
}
Data.AMOUNTS = {}

-- Fields only used here: needs / unless = a spell you must know, or must not;
-- alsoUnless = also stops counting once you know it; enchants = the weapon
-- enchants that count as the buff; shield = only with a shield in hand;
-- prefer = { spell, line }: the line to cast first while you know that spell;
-- twice = { spell, order }: while you know that spell, two lines are wanted, the
-- first ones in order that aren't up; yields = { spell, key }: gives way to that
-- buff while it's known and ticked.
-- kind: read by ReminderRetail.lua. "stance": forms = the one for each
-- specialization. "ally": a buff you keep on someone else; aura = its id when
-- that isn't the spell, onMe = the buff you wear while it's on someone,
-- me = yourself counts, solo = asked for alone too, instance = in a group's
-- instance only, role = who a click goes on, roleOnly = and nobody else,
-- glow = the game lights its button while it's missing. "demon": the wrong one out.
-- fight = seen in a fight (a stance: only there).
Data.CLASS_BUFFS = {
    PALADIN = {
        { key = "paladinaura", label = L["Aura"], menu = L["Important auras"], on = true, own = true,
          lines = { { 32223 }, { 317920 }, { 465 } } },
        { key = "rite", on = true, lines = { { 433583 }, { 433568 } }, also = { { 433584 }, { 433550 } },
          enchants = { 7143, 7144 } },
        -- Beacon of Virtue (200025) takes Beacon of Light's place.
        { key = "beacon", kind = "ally", on = true, unless = 200025, lines = { { 53563 } },
          me = true, instance = true, role = "TANK", glow = true, fight = true },
        { key = "beaconfaith", kind = "ally", on = true, lines = { { 156910 } },
          me = true, instance = true, glow = true, fight = true },
    },
    DRUID = {
        { key = "symbiotic", kind = "ally", on = true, lines = { { 474750 } }, onMe = 474754 },
        { key = "moonkin", kind = "stance", lines = { { 24858 } }, forms = { [102] = 24858 }, fight = true },
    },
    EVOKER = {
        { key = "sourcemagic", kind = "ally", on = true, lines = { { 369459 } },
          instance = true, role = "HEALER", roleOnly = true, fight = true },
        { key = "scales", kind = "ally", on = true, lines = { { 360827 } },
          instance = true, role = "TANK", cooldown = true, fight = true },
        { key = "timelessness", kind = "ally", on = true, lines = { { 412710 } }, instance = true },
        { key = "weyrnstone", kind = "ally", on = true, label = L["Weyrnstone"], lines = { { 408233 } }, aura = 410318,
          instance = true, cooldown = true },
    },
    PRIEST = {
        { key = "shadowform", on = true, lines = { { 232698 } }, also = { { 194249 } } },
    },
    ROGUE = {
        { key = "lethal", on = true, menu = L["Lethal poison"], lines = { { 381664 }, { 8679 }, { 315584 }, { 2823 } },
          twice = { 381801, { 4, 1, 3, 2 } } },
        { key = "nonlethal", on = true, menu = L["Non-lethal poison"], lines = { { 5761 }, { 381637 }, { 3408 } },
          twice = { 381801, { 3, 2, 1 } } },
    },
    SHAMAN = {
        -- Elemental Orbit (383010) lets Earth Shield sit beside another shield.
        { key = "shield", label = L["Shield"], on = true, own = true, lines = { { 52127 }, { 192106 } },
          also = { { 974 } }, alsoUnless = 383010, prefer = { 61295, 1 } },
        { key = "earthshield", on = true, own = true, needs = 383010, lines = { { 974 } }, also = { { 383648 } } },
        { key = "windfury", on = true, lines = { { 33757 } }, also = { { 319773 } }, enchants = { 5401 } },
        { key = "flametongue", on = true, unless = 382021, lines = { { 318038 } }, also = { { 319778 } }, enchants = { 5400 } },
        { key = "earthliving", on = true, lines = { { 382021 } }, also = { { 382022 } }, enchants = { 6498 } },
        { key = "tidecaller", on = true, shield = true, lines = { { 457481 } }, also = { { 457496 } }, enchants = { 7528 } },
        { key = "thunderstrike", on = true, shield = true, yields = { 457481, "tidecaller" }, lines = { { 462757 } }, also = { { 462742 } }, enchants = { 7587, 7528 } },
        { key = "earthally", kind = "ally", needs = 383010, label = L["Ally"], menu = L["Earth Shield on an ally"],
          lines = { { 974 } }, role = "TANK" },
    },
    WARLOCK = {
        { key = "sacrifice", on = true, lines = { { 108503 } }, also = { { 196099 } } },
        { key = "soulstone", kind = "ally", lines = { { 20707 } }, me = true, solo = true, role = "HEALER", cooldown = true },
        { key = "demon", kind = "demon", on = true, unmounted = true, label = L["Demon"], menu = L["Wrong demon out"], lines = {} },
    },
    WARRIOR = {
        { key = "stance", kind = "stance", on = true, unmounted = true, menu = L["Stance for your specialization"],
          lines = { { 386164 }, { 386196 }, { 386208 } }, forms = { [71] = 386164, [72] = 386196, [73] = 386208 } },
    },
}

-- A warlock's demons and their creature families, the other looks each can wear included.
Data.DEMONS = {
    { key = "felguard", summon = 30146, families = { [29] = true, [104] = true } },
    { key = "imp", summon = 688, families = { [23] = true, [100] = true } },
    { key = "voidwalker", summon = 697, families = { [16] = true, [101] = true } },
    { key = "sayaad", summon = 366222, families = { [17] = true, [102] = true, [302] = true } },
    { key = "felhunter", summon = 691, families = { [15] = true, [103] = true } },
}

-- WoW: Forever's own: nothing on retail answers to them.
Data.MAGE_ARMORS, Data.TRACKING, Data.SACRIFICE_DEMONS, Data.GATHER_TRACKING, Data.STATS = {}, {}, {}, {}, {}
Data.DEMONIC_SACRIFICE, Data.FIND_TREASURE, Data.CAMP, Data.SLEEPING_BAG, Data.CENSER = nil, nil, nil, nil, nil

-- Oils and stones, in Auto's order; item: the name to show when the client hasn't
-- loaded its own yet. A bow takes an oil too, and only it takes the shots.
Data.WEAPON_BUFFS = {
    { key = "whetstone12", item = "Refulgent Whetstone", weapon = "BLADED", items = { 237370, 237371 } },
    { key = "weightstone12", item = "Refulgent Weightstone", weapon = "BLUNT", items = { 237367, 237369 } },
    { key = "phoenix", item = "Thalassian Phoenix Oil", items = { 243733, 243734 } },
    { key = "smuggler", item = "Smuggler's Enchanted Edge", items = { 243737, 243738 } },
    { key = "dawn", item = "Oil of Dawn", items = { 243735, 243736 } },
    { key = "zoomshots", item = "Laced Zoomshots", weapon = "RANGED", items = { 257749, 257750 } },
    { key = "boomshots", item = "Weighted Boomshots", weapon = "RANGED", items = { 257751, 257752 } },
    { key = "whetstone11", item = "Ironclaw Whetstone", weapon = "BLADED", items = { 222502, 222503, 222504 } },
    { key = "weightstone11", item = "Ironclaw Weightstone", weapon = "BLUNT", items = { 222508, 222509, 222510 } },
    { key = "algari", item = "Algari Mana Oil", items = { 224105, 224106, 224107 } },
    { key = "toxins", item = "Oil of Deep Toxins", items = { 224111, 224112, 224113 } },
    { key = "beledar", item = "Oil of Beledar's Grace", items = { 224108, 224109, 224110 } },
}
Data.RANGED = {}
Data.SHOOTS = { [2] = true, [3] = true, [18] = true }

-- Food that leaves Well Fed, and the buffs that count: Well Fed, its Hearty
-- version, and the few foods whose buff has a name of its own.
Data.WELL_FED, Data.WELL_FED_ALSO, Data.FOOD_SPELL = 461960, { 1232076 }, nil
Data.FOOD_BUFFS = { 439413, 454497, 455290, 455325, 456363, 456413, 456576, 456577, 456578 }
Data.FOODS = {}
for _, id in ipairs({
    197772, 197774, 197775, 197776, 197777, 197778, 197779, 197780, 197781, 197782, 197783, 197784, 197785, 197786,
    197787, 197788, 197789, 197790, 197791, 197792, 202290, 204072, 222702, 222703, 222704, 222705, 222706, 222707,
    222708, 222709, 222710, 222711, 222712, 222713, 222714, 222715, 222716, 222717, 222718, 222719, 222721, 222722,
    222723, 222724, 222725, 222726, 222727, 222728, 222729, 222730, 222731, 222736, 222740, 222750, 222751, 222752,
    222753, 222754, 222755, 222756, 222757, 222758, 222759, 222760, 222761, 222762, 222763, 222764, 222765, 222766,
    222767, 222769, 222770, 222771, 222772, 222773, 222774, 222775, 222776, 222777, 222778, 222779, 222784, 223966,
    223967, 223968, 225592, 225855, 233062, 233118, 235805, 235853, 242274, 242275, 242276, 242277, 242278, 242280,
    242281, 242282, 242283, 242284, 242285, 242286, 242287, 242288, 242289, 242290, 242291, 242292, 242293, 242294,
    242295, 242296, 242297, 242298, 242299, 242301, 242302, 242303, 242304, 242305, 242306, 242307, 242308, 242309,
    242746, 242747, 242748, 242749, 242750, 242752, 242753, 242754, 242755, 242756, 242757, 242758, 242759, 242760,
    242761, 242762, 242763, 242764, 242765, 242766, 242767, 242768, 242769, 242770, 242771, 242772, 242773, 242774,
    242775, 242776, 255847, 255848, 268679, 268680, 275258, 275259, 275260, 275261, 275262, 275263,
}) do Data.FOODS[id] = true end

-- Flasks and augment runes, strongest first: { item, the buff it gives }.
Data.FLASKS = {
    { 245926, 1235057 }, { 245929, 1235111 }, { 245931, 1235110 }, { 245933, 1235108 }, { 241320, 1235057 },
    { 241322, 1235108 }, { 241324, 1235110 }, { 241326, 1235111 }, { 241334, 1239355 }, { 245927, 1235057 },
    { 245928, 1235111 }, { 245930, 1235110 }, { 245932, 1235108 }, { 241321, 1235057 }, { 241323, 1235108 },
    { 241325, 1235110 }, { 241327, 1235111 }, { 212728, 431971 }, { 212731, 431972 }, { 212734, 431973 },
    { 212738, 431974 }, { 212741, 432021 }, { 212747, 432473 }, { 212271, 431971 }, { 212274, 431972 },
    { 212277, 431973 }, { 212280, 431974 }, { 212283, 432021 }, { 212289, 432403 }, { 212292, 432430 },
    { 212295, 432497 }, { 212298, 432452 }, { 212301, 432473 }, { 212727, 431971 }, { 212730, 431972 },
    { 212733, 431973 }, { 212736, 431974 }, { 212740, 432021 }, { 212746, 432473 }, { 212270, 431971 },
    { 212273, 431972 }, { 212276, 431973 }, { 212279, 431974 }, { 212282, 432021 }, { 212300, 432473 },
    { 212725, 431971 }, { 212729, 431972 }, { 212732, 431973 }, { 212735, 431974 }, { 212739, 432021 },
    { 212745, 432473 }, { 212269, 431971 }, { 212272, 431972 }, { 212275, 431973 }, { 212278, 431974 },
    { 212281, 432021 }, { 212299, 432473 },
}
Data.RUNES = {
    { 259085, 1264426 }, { 246492, 1242347 }, { 243191, 1234969 }, { 224572, 453250 },
}

Data.SAMPLE[3] = { key = "shield", kind = "self", short = L["Shield"], icon = I .. "Spell_Nature_LightningShield" }

local byKey = {}
for _, fam in ipairs(Data.FAMILIES) do
    byKey[fam.key] = fam
    fam.ids = fam.buffs or fam.single
end
Data.byKey = byKey
