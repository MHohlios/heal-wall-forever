# HealWall: product requirements

A small click-healing addon for World of Warcraft: Forever (client 1.60.1).

**Status:** draft, December 3, 2026. Nothing is built yet.

## Why

HealBot works, but it is far too complicated to configure, and it treats unimportant
debuffs as urgent. In one instance, a campfire rest debuff was flagged as something to
cure, which made it hard to heal.

HealWall does much less. It is built for one player, works with almost no setup, and only
asks for attention when there is something the healer can do.

## Principles

1. **Actionable or invisible.** If I can't cure it, I don't see it.
2. **Opinionated over configurable.** A setting has to earn its place.
3. **Informed choice.** HealWall says what a debuff is. I decide whether to dispel it.

## Requirements: version 1

### Frames

| ID | Requirement |
|---|---|
| F1 | One bar per group member, including me, for solo, party and raids of up to 40. |
| F2 | The health bar is filled with the player's class color, muted. |
| F3 | Each bar is 90% health and 10% mana by height. |
| F4 | Characters that don't use mana get a full-height health bar. |
| F5 | Tanks first within each party group, then healers, then everyone else. |
| F6 | Out-of-range players fade. Dead and offline players are clearly marked. |
| F7 | The frame can be dragged and locked. It has one size setting, a scale slider, and in a raid the other groups can sit right or left of my group. |

F4 and F6 were added while drafting, not requested.

In a raid, my own group is shown big and the rest of the raid compact beside it, as
described in "Raids: my group big, the rest compact" below.

F5 uses the group's assigned roles. If nobody has set roles, the game's normal order is
used. Pinning a tank by hand is a later item.

### Click healing

| ID | Requirement |
|---|---|
| C1 | Clicking a player's bar casts on that player without changing my target. |
| C2 | Left, Right, Middle, Button 4 and Button 5 work, each plain or with Shift, Ctrl or Alt. |
| C3 | Each binding is a spell dropdown and a rank dropdown. |
| C4 | The rank dropdown starts with **Latest**, for Latest rank, the default, then lists known ranks from highest to lowest. |
| C5 | **Latest rank** moves up when I train a new rank. A chosen rank never changes. |
| C6 | Bindings are saved per character. Both talent specs share one set, unless I choose a separate set for each spec. |
| C7 | Binding changes made in combat apply when combat ends, and HealWall says so. |
| C8 | Besides a spell, a click can target the player, set them as my focus, or open their menu. |

The bindings screen is one list:

| Click | Spell | Rank |
|---|---|---|
| Left | Power Word: Shield | Latest rank |
| Shift + Left | Flash Heal | Rank 3 |
| Button 5 | Abolish Disease | Latest rank |
| Shift + Button 5 | Dispel Magic | Latest rank |

### Priest auras

| ID | Requirement |
|---|---|
| A1 | **Renew:** small icon with time left, for my own Renew. |
| A2 | **Weakened Soul:** small icon with time left, so I know when I can shield again. |
| A3 | **Prayer of Mending:** a larger icon in its own fixed spot, with charges left. It pulses when it lands on someone new, so I can see who it jumped to. |
| A4 | Each aura always sits in the same place on the bar, away from the dispel icons. |

The list is fixed for Priests. Other healing classes get their own short list when I play
one.

### Dispels

See the next section for the design.

| ID | Requirement |
|---|---|
| D1 | Show only debuffs my character can cure now. A Priest never sees curses. |
| D2 | Learning a new cure turns on its debuff type automatically. |
| D3 | Each shown debuff has an icon, a border colored by type, and its time left. |
| D4 | Hovering over the icon shows the game's tooltip, including in combat. |
| D5 | Clicking on the icon still casts on the player beneath it. |
| D6 | Rest, campfire and similar debuffs never raise an alert. |
| D7 | Serious debuffs look clearly different from minor ones. |
| D8 | The bindings screen warns me if I know a cure but have no click for it. |
| D9 | Crowd control I can't cure, such as most fears, shows as a grey edge, and on big bars as its icon in a grey border and its name, so I heal through it. |
| D10 | Compact bars show Loud debuffs too, with a thicker edge that pulses once. |
| D11 | Debuffs on the game's own priority list are Loud when I can cure them and grey when I can't. |
| D12 | I can choose to show a curable debuff by coloring the whole health bar instead of its edge. |
| D13 | A friend under mind control shows a magenta edge and an "MC" tag. |

### Missing buffs

| ID | Requirement |
|---|---|
| B1 | Out of combat, each player's bar shows an icon for each of my buffs they miss. A button above the display casts the next one, with a count of players under it for each buff: everyone's, the whole raid's in a raid (B17). |
| B2 | A Priest keeps up Power Word: Fortitude and Shadow Protection on everyone, Divine Spirit on everyone with mana, and Inner Fire on myself. Only spells I know count. |
| B3 | Any rank from any caster counts, and so does the group prayer. A timed buff with under 2 minutes left counts as missing. |
| B4 | Pets and dead, offline or unseen players are left out. |
| B5 | The button picks the first buff anyone in range misses, in the order Fortitude, Spirit, Shadow Protection, Inner Fire: on me, then my group, then the other groups. It follows people in and out of range by itself. |
| B6 | With only players out of range left, the button is grey, names the first and does nothing. With nothing missing, it hides. |
| B7 | A player whose cast fails waits behind the others for a few seconds. |
| B8 | One click or key press casts one spell and keeps my target. "Cast next missing buff" can be bound to a key or the mouse wheel. |
| B9 | It all hides while the game keeps buffs secret: in combat, encounters and PvP matches. |
| B10 | A Buffs page in the settings unticks the buffs I don't want to keep up, for this character. |
| B11 | In combat, the button becomes a button for a battle buff, a buff on me: Inner Fire. Red with "missing: click to cast" while it's missing, grey with its time left while it's up. A click or the key casts the highest known rank on me, while it's up too; I chose this over a key-only button, since the game passes clicks through its aura buttons. |
| B12 | The Buffs page's "In combat too" section unticks the battle buff, for this character. It starts ticked. |
| B13 | A "Buff button size" choice, shared by all my characters, makes both buttons Large, as today and by default, or Small: a single icon with its target's name, or Inner Fire's time left, beside it. |
| B14 | Out of combat, a click on a buff's tile casts that buff alone, on the first player missing it in the button's order who is in range and whose last cast didn't fail: me, then my group, then the other groups in group order. Its tooltip names them; with nobody in range the tile fades, names the first who is too far and does nothing. |
| B15 | Out of combat, the button and a buff's tile cast its Prayer on me instead when enough need the buff, I know the Prayer and I carry its candle, or the game says it needs none. A Forever Prayer buffs every party and raid member within 100 yd, so everyone alive, online and seen by the client who misses it counts. The button names the Prayer with "<n> need it", "<n> in the raid need it" in a raid, or "×<n>" when Small. Without the candle, without the mana, or for a few seconds after the Prayer fails, they cast the single buff and say why. |
| B16 | A "Use a Prayer when" choice for this character: Never, 2+ need it, 3+ (the default), or Always (at least 1 needs it). |
| B17 | In a raid, the button and the tiles under it count the whole raid, as a Forever Prayer buffs everyone in it: B16's threshold counts everyone in the raid who misses the buff. No tiles sit beside the other groups' labels, in any layout. |
| B18 | There is no choice of raid groups to buff: every group counts and no label fades. A `raidGroups` left in saved data by an older version does nothing. |
| B19 | Outside a raid, B17 changes nothing: the party is the whole group. |

It works in a party, a raid or alone, in town too. The list is fixed for Priests; other
classes see nothing.

### Consumables

| ID | Requirement |
|---|---|
| K1 | Out of combat, a row of small icons under the missing-buff button and its tiles shows each consumable I want where I am and lack. Solo is not in a group, Group is a party and Raid is a raid. |
| K2 | A buff on me shows in red when it's missing or has under 2 minutes left. Clicking it uses one from my bags; a weapon oil goes on my main hand. With none in my bags it's grey with a "0" and does nothing. |
| K3 | Any buff food counts every buff food, and a click eats the best buff food I carry and am high enough level to eat. |
| K4 | A potion to carry shows in orange with "have/want", such as "3/5", when I carry fewer than I want. A click does nothing. |
| K5 | Hovering an icon names it, says where it's missing and how many I carry. |
| K6 | A Consumables page in the settings has a row for each type: Food, Alcohol, three Elixir rows, Flask, Weapon oil, Mana potion and Healing potion. Each row's pull-down picks one of its type's items, with its cost, or None, and ticks it for Solo, Group and Raid, for this character. An item picked in two rows reminds me once. |
| K7 | Each spec group keeps its own rows. The reminders follow the spec in use; a spec change in combat applies when combat ends. A "Consumables for" switch on its own card above the table picks which spec's rows the page edits, marking the one in use. A character with one spec sees no switch. |

The lists are fixed; adding my own items is left for later. Every class sees them. Each
type's items, in the order its pull-down lists them after None:

| Type | Items (cost) |
|---|---|
| Food | Any buff food ($), Nightfin Soup ($), Runn Tum Tuber Surprise ($) |
| Alcohol | Rumsey Rum Black Label, Rumsey Rum Dark, Rumsey Rum Light, Gordok Green Grog (all $) |
| Elixir | Elixir of Wisdom ($), Elixir of Greater Intellect ($$), Mageblood Elixir ($), Greater Mageblood Elixir ($$), Arcane Elixir ($$), Greater Arcane Elixir ($$$), Elixir of Shadow Power ($$), Elixir of Fortitude ($) |
| Flask | Flask of Distilled Wisdom, Flask of Supreme Power (both $$$) |
| Weapon oil | Lesser Mana Oil ($), Brilliant Mana Oil ($$), Lesser Wizard Oil ($), Wizard Oil ($), Brilliant Wizard Oil ($$) |
| Mana potion | Major Mana Potion ($$), Superior Mana Potion ($): 5 wanted, or 10 in raids |
| Healing potion | Major Healing Potion ($), Superior Healing Potion ($): 3 wanted |

Both specs start with the rows from before the pull-downs, keeping what I ticked:

| Row | Starts with | Defaults |
|---|---|---|
| Food | Any buff food | Solo, Group, Raid |
| Alcohol | Rumsey Rum Black Label | Raid |
| Elixir | Elixir of Greater Intellect | Raid |
| Elixir | Greater Mageblood Elixir | Raid |
| Elixir | None | none |
| Flask | Flask of Distilled Wisdom | none |
| Weapon oil | Brilliant Mana Oil | Raid |
| Mana potion | Major Mana Potion | Group, Raid |
| Healing potion | Major Healing Potion | none |

Every item, buff spell and enchant ID comes from the Forever client's own data for build
1.60.1.71427, read from wago.tools' DB2 tables (`ItemSparse`, `Item`, `ItemXItemEffect`,
`ItemEffect`, `SpellEffect`, `SpellName`, `SpellItemEnchantment`). Each item's use spell is the
buff it leaves, except the oils, whose spells put an enchant on the weapon, and the two named
foods, whose "Nutritious Food" spell triggers the Well Fed buff checked:

| Item | Item ID | Buff checked |
|---|---|---|
| Nightfin Soup | 13931 | aura 1249520 |
| Runn Tum Tuber Surprise | 18254 | aura 1248421 |
| Rumsey Rum Black Label | 21151 | aura 25804 |
| Rumsey Rum Dark | 21114 | aura 25722 |
| Rumsey Rum Light | 20709 | aura 25037 |
| Gordok Green Grog | 18269 | aura 22789 |
| Elixir of Wisdom | 3383 | aura 3166 |
| Elixir of Greater Intellect | 9179 | aura 11396 |
| Mageblood Elixir | 20007 | aura 24363 |
| Greater Mageblood Elixir | 250341 | aura 1250948 |
| Arcane Elixir | 9155 | aura 11390 |
| Greater Arcane Elixir | 13454 | aura 17539 |
| Elixir of Shadow Power | 9264 | aura 11474 |
| Elixir of Fortitude | 250334 | aura 1250928 |
| Flask of Distilled Wisdom | 13511 | aura 17627 |
| Flask of Supreme Power | 13512 | aura 17628 |
| Lesser Mana Oil | 20747 | main-hand enchant 2625 |
| Brilliant Mana Oil | 20748 | main-hand enchant 2629 |
| Lesser Wizard Oil | 20746 | main-hand enchant 2626 |
| Wizard Oil | 20750 | main-hand enchant 2627 |
| Brilliant Wizard Oil | 20749 | main-hand enchant 2628 |
| Superior Mana Potion | 13443 | carried count |
| Major Mana Potion | 13444 | carried count |
| Superior Healing Potion | 3928 | carried count |
| Major Healing Potion | 13446 | carried count |

Forever has no "Mageblood Potion"; its Mageblood Elixir (20007, 12 mana per 5) takes that
place. Forever's Elixir of Fortitude is its own item, 250334, not the original's 3825, which
Forever names Elixir of Lesser Fortitude. A few items also come as a second Forever copy of
the same name that needs only level 1, with the same use spell: Rumsey Rum Dark 287972 (aura
25722), Lesser Wizard Oil 287979 (enchant 2626), Superior Mana Potion 288897 (spell 17530)
and Superior Healing Potion 288896 (spell 4042). HealWall counts and uses each copy as the
item, the original first. Major Healing Potion 223913 is left out: its spell, 450106, heals
1,500, not the original's 1,750.

A click uses only an item I'm high enough level for, by each item's required level in the
same build (Elixir of Shadow Power 40, Lesser Wizard Oil 30, its copy 1, and so on); with
only items above my level the icon is grey with "0", as for food.

**Well Fed.** Forever reworked buff food: eating a "Nutritious Food" spell triggers one of a
few shared "Well Fed" spells after a while, which then scale with level. HealWall keeps a
known list: the 121 foods whose use spell triggers a buff (item class 0, subclass 5, with a
periodic trigger aura 23 or 227), plus five the game files under subclass 8: Prowler Steak
(238637, buff 1225778), Sunrise Omelette (238639, buff 1225780), Smoked Redgill (232438, buff
470367), Darkclaw Bisque (232436, buff 470361) and Pine Nut Butter (206177, buff 19705). With
the 22 buff spells they lead to, all are taken from the same build. Matching those spell IDs
is sturdier than matching the name "Well Fed": the name changes with the game's language, a
list of IDs can't catch an unrelated aura of the same name (the Shadow Protection Potion
problem), and some foods give buffs with other names. Dirge's Kickin' Chimaerok Chops gives
"Increased Stamina", Smoked Redgill "Increased Healing Power" and Darkclaw Bisque "Increased
Spell Damage", and each counts as Well Fed. The food list is grouped by the level each food needs,
also from that build, highest first, so a click eats the best food I carry that I'm high
enough level to eat, never one I can't use yet; with only those, the icon is grey. A new food
in a later patch needs adding by hand.

### Spell alerts

| ID | Requirement |
|---|---|
| S1 | When a watched spell I cast comes off cooldown, "<Spell> ready" with its icon shows a little above the middle of the screen, clear of my character and over every window, the settings included, for 2 seconds, then fades, and its sound plays on the Master channel. Up to 3 alerts that show at once stack upward, each for its full 2 seconds; a 4th takes the place of the one shown longest, so the stack stays on screen. |
| S2 | Each cooldown alerts once. Casting the spell again restarts it; a spell I don't cast never alerts again. |
| S3 | An alert ticked "In combat only" is skipped when I'm out of combat as its cooldown ends. |
| S4 | An Alerts page in the settings, after Consumables and only for Priests, lists up to 7 watched spells, as many as fit the page, each with a spell pull-down, a Sound pull-down (None or a game sound), an "In combat only" box and a cross that removes it. "+ Add a spell" adds the first spell I know with a cooldown that isn't listed, with the Chime and In combat only. "Show a test alert" shows the first row's alert with its sound, or Prayer of Mending with the Chime. |
| S5 | Each spec group keeps its own list, for this character, empty at first. The alerts follow the spec in use. An "Alerts for" switch on a Spec card picks which spec's list the page edits, as on the Consumables page. |
| S6 | The spell pull-down lists the priest spells I know whose cooldown is longer than the global cooldown, less those another row watches. |

**How HealWall knows.** The game makes `C_Spell.GetSpellCooldown` secret in combat, but never
my own `UNIT_SPELLCAST_SUCCEEDED`. So my successful cast of any rank of a watched spell
starts one timer for its cooldown. Out of combat it reads the game's cooldown when that
isn't secret and is longer than the global cooldown. The game publishes a cast's cooldown
only after the cast's event, so until it can be read HealWall listens to
`SPELL_UPDATE_COOLDOWN` and restarts the timer from the game's cooldown. Each cooldown the
game gives is saved per character, spec group and rank in
`HealWallCharDB.alertCooldownsBySpec[group][spellID]`, in seconds, so one a talent or set
bonus shortens, such as Mind Blast's, is learned the first time I cast the spell out of
combat in that spec, and one spec's talents never time the other's. In combat, and whenever the game's can't be read, the
timer uses the learned cooldown, or the one listed below until one is learned. **Limits:**
until I cast a spell out of combat its talents don't count, and a cooldown reset early in
combat still alerts at the usual time, since HealWall can't see the reset. Nothing runs between
alerts: there is no OnUpdate, one C_Timer a running cooldown, and the fade is an animation.

Every spell, rank and cooldown comes from the Forever client's own data for build
1.60.1.71427: the spells in `SkillLineAbility` for the Discipline, Holy and Shadow skill lines
(613, 56, 78) whose `SpellCooldowns` `CategoryRecoveryTime` or `RecoveryTime` is over 1.5
seconds, each active in `SpellMisc`. The list is fixed; a new spell in a later patch needs
adding by hand.

| Spell | Cooldown | Rank IDs |
|---|---|---|
| Chastise | 2 min | 1277331, 1277332, 1277333, 1277334, 1277335 |
| Circle of Healing | 6 s | 401946 |
| Confounding Flash | 2 min | 1277455 |
| Contingency Plan | 10 min | 1277462, 1277634, 1277638, 1277639, 1277640 |
| Dark Sacrifice | 10 min | 1277324, 1277325, 1277326, 1277327, 1277328 |
| Desperate Prayer | 10 min | 13908, 19236, 19238, 19240, 19241, 19242, 19243 |
| Devouring Plague | 24 s | 2944, 19276, 19277, 19278, 19279, 19280 |
| Dispersion | 2 min | 425294 |
| Divine Grace | 10 min | 1277370, 1277371, 1277372, 1277374, 1277376, 1277377, 1277378 |
| Elune's Grace | 5 min | 2651 |
| Eye of the Void | 3 min | 402789 |
| Fade | 30 s | 586, 9578, 9579, 9592, 10941, 10942 |
| Fear Ward | 3 min | 6346 |
| Feedback | 3 min | 13896, 19271, 19273, 19274, 19275 |
| Homunculi | 2 min | 402799 |
| Inner Focus | 3 min | 14751 |
| Lightwell | 10 min | 724, 27870, 27871 |
| Mind Blast | 8 s | 8092, 8102, 8103, 8104, 8105, 8106, 10945, 10946, 10947 |
| Pain Suppression | 3 min | 402004 |
| Penance | 12 s | 402174, 1240720, 1240721, 1316995 |
| Power Infusion | 3 min | 10060 |
| Power Word: Barrier | 3 min | 425207 |
| Power Word: Shield | 4 s | 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 |
| Prayer of Mending | 10 s | 401859, 1240826, 1240827 |
| Psychic Scream | 30 s | 8122, 8124, 10888, 10890 |
| Shadow Word: Death | 12 s, later ranks 18 s | 401955; 1309595, 1309633, 1309635, 1309636 |
| Shadowfiend | 5 min | 401977 |
| Silence | 45 s | 15487 |
| Starshards | 30 s | 10797, 19296, 19299, 19302, 19303, 19304, 19305 |
| Vampiric Embrace | 30 s | 15286 |
| Void Plague | 6 s | 425204 |

The sounds are game sound kits, each in that build's `SoundKit` and `SoundKitEntry`:

| Sound | Sound kit | File |
|---|---|---|
| Chime | 18019 | sound/interface/ui_bnettoast.ogg |
| Raid warning | 8959 | sound/interface/raidwarning.ogg |
| Ready check | 8960 | sound/interface/readycheck.ogg |
| Alarm | 12889 | sound/interface/alarmclockwarning3.ogg |

## Dispel design

### The constraint

Forever hides debuff details from addons in combat. An addon can ask the game to draw
debuffs that match a filter, but it can't read what was drawn.

**A general "ignore this debuff" list can't work in combat.** Blizzard's code refuses to
filter friendly players' debuffs by spell ID, except for spells it marks as never secret.
The stated reason is to stop addons from giving exact encounter instructions.

So HealWall filters by the *kind* of debuff and helps me judge the rest quickly.

### Two levels

| Level | Which debuffs | What I see |
|---|---|---|
| **Quiet** | Any debuff I can cure | Small icon with a type-colored border, and a thin edge in the type color. The bar keeps its class color. |
| **Loud** | Debuffs I can cure that are also crowd control, that the game flags as boss or role debuffs, or that are on the game's priority list | The bar's edge lights up thicker in the type color and pulses once, on big and compact bars. No sound. |
| **Grey** | Crowd control and priority debuffs I can't cure | A grey (#9aa0a6) edge as wide as the curable one, and, for crowd control only, on big bars its icon in a grey border after the curable icons and its name on the status line. A grey priority debuff is its edge alone. A debuff that is both crowd control and priority shows once, as crowd control. Heal through it. |

Mind control isn't a debuff level but has its own mark: a magenta (#8a1f5c) edge and an "MC"
tag where the status goes. The game keeps who is charmed secret, so HealWall hands
`UnitIsCharmed` straight to `SetAlphaFromBoolean` and never reads it.

### Which mark wins

When several apply, one wins, highest first: **curable Loud**, then **curable** (the edge or
the Whole-bar color), then **mind control**, then **grey**. Each mark sits a frame level
above the one after it and is at least as wide, so in Edge mode the winner's edge covers
the lower ones without HealWall knowing which auras are there. In Whole-bar mode the color
fills the bar and covers nothing: it sits under the grey and mind-control edges, which
still frame it, so the bar tells me about both marks, and the heals on the way sit over
those edges, so a heal reaching the bar's end shows whole at 96% or 99% health. Only the edges
compete: a grey crowd control icon comes after the curable icons, and its name and the "MC" tag
draw over a Whole-bar color. The levels live in one place, `Layout.lua`.

Quiet is the important half of the HealBot fix: a minor debuff never hides the health bar.

### Reading it at a glance

- **Cure label.** The icon shows the click that cures it, such as `5` for disease or `S5`
  for magic. The game can print custom text for each dispel type.
- **Debuff name.** The first debuff's name can appear in small text on the bar, so I often
  won't need to hover. The game can fill this in too.
- **Tooltip.** Hover over the icon for the full description.

### Keeping out the campfire

1. Uncurable debuffs are never shown, except crowd control and the game's priority debuffs,
   in grey (D9, D11). If the campfire debuff has no dispel type, this alone fixes it.
2. Permanent and very long debuffs are hidden. The limit is 1 hour, so that 30-minute world
   diseases such as Maggot Slime still show.
3. Spell IDs the game does allow filtering on go in a short built-in ignore list.

I don't know the campfire debuff's dispel type yet. Milestone 0 finds out.

### Ideas to test, not promises

- **`AddBlockedAura`.** An undocumented function that may hide a single debuff instance.
- **Debuff journal.** Out of combat, details may be readable. HealWall could record what it
  sees, which would help tune the long-debuff limit and the built-in ignore list.

## Raids: my group big, the rest compact

- **My group:** one column, 130 × 40 bars with everything a bar shows, its pets
  on half-height bars under it, and "Group 3 (you)" in gold above it. In a party or alone
  this is all that shows, with no label.
- **Rest of the raid:** the other groups beside it on compact 66 × 20 bars (pets 66 × 10),
  four groups across and two rows down in group-number order, each labelled "G1" to "G8".
  They sit right of my group, or left of it, mirrored with the first group nearest mine, as
  the "Other raid groups go" setting chooses for all my characters.
  A compact bar shows health in class color, a 2-pixel mana strip, incoming heals, a small
  aggro corner, range fade, dead and offline, the name cut to fit, Renew and Prayer of
  Mending as small green and gold squares, anyone's Power Word: Shield as a white square
  before Renew, and the newest curable debuff as a small icon bordered in its type's color,
  with my Weakened Soul as a dark red square before it. The name stops before the Shield
  square and the status text before the Weakened Soul square. Its Loud edge is 3 pixels and pulses once, and its grey and mind-control edges are as thin as the curable one; it has no cure label, times or charges. Clicks
  and the click tooltip work as on a big bar.
- **Changing groups:** HealWall finds my group from the raid roster. If I'm moved in
  combat, my column switches to the new group when combat ends; the game doesn't allow
  the change in combat.
- **All big:** two choices for all my characters, `HealWallDB.smallRaidLayout` for raids
  of up to 10 players ("mine", the default, or "both") and `bigRaidLayout` for bigger ones
  ("mine", the default, or "all"), show every other group big instead: 130 × 40 bars with
  everything my group's bars show, four columns to a row with mine first and the rest in
  group-number order, 8 pixels apart across and down, on the chosen side. Their labels read
  "G1" to "G8" at my label's size.
  The raid's player count picks the choice, so the layout switches by itself as the raid
  crosses 10 players, once combat ends. Outside a raid nothing changes.
- **All small:** either choice can also be "small": every group, mine included, on compact bars, four to a row with mine first and the rest in group-number order, mirrored on the left side, my label a gold "G6 (you)"; my group's compact column is a header set of its own, shown only then.
- **Above my column:** on the left side, in every layout, the buff button, its tiles and the
  consumable row line up with my column's right edge and grow left, over the raid groups; on
  the right side they line up with its left edge. The screen clamp keeps all of them on
  screen, and a side or layout change re-anchors them only out of combat.

Each column is its own secure group header, with a pet header under it. A column keeps its
place and only its group filter changes, out of combat. Each compact column keeps its
width, so groups never overlap; an empty one takes no height, and a second-row group sits
right under the group above it and its pets. Each other group has both a compact and a big
column, always placed; the layout not in use has its headers' `showRaid` off, so it shows
nobody, like an empty group, and no bar ever changes size or parts.

## Not in version 1

- Alert sounds. The game can play a sound when a named debuff lands, so this is possible
  later.
- A focus picker for the big panel, such as Tanks or another group instead of my own
- Skins, profiles, or import and export
- Custom bar colors, fonts or textures
- Enemy, target, focus or pet frames
- Automatic choice of spell or target, except for missing buffs
- Sorting by health, since health values are hidden in combat

**Later, if missed:** incoming heals, shield amounts, hand-pinned tanks.

## Feasibility

| Need | Evidence | Confidence |
|---|---|---|
| Class-colored health, mana bar | Other installed addons pass hidden values straight to status bars | High |
| Click casting with ranks | HealBot binds names such as `Flash Heal(Rank 3)` | High |
| Tanks first | Blizzard's secure group header supports `groupBy = "ASSIGNEDROLE"` | High, if roles are set |
| Only debuffs I can cure | Blizzard documents `HARMFUL\|RAID` as harmful auras the player can dispel. HealBot filters by dispel type | High |
| Renew and Prayer of Mending | Blizzard's source always allows spell ID filters for buffs on group members | High |
| Prayer of Mending jumps | `AddAuraShownAnimation` and `SetApplicationCount` exist. Whether a jumped buff still counts as mine is unknown | Medium: test it |
| Weakened Soul | It is a debuff, so the spell ID block applies unless the game marks it never secret. HealBot's fallback matches its traits: no dispel type, 15 seconds or less, cast by me, not a boss or role debuff | Medium: test it |
| Tooltip in combat | `tooltipHideInCombat` defaults to false in Blizzard's source | Medium: test it |
| Click through the icon | Aura buttons always propagate input. HealBot turns their mouse handling off | Medium: test it |
| Custom cure label and debuff name | `SetDispelTypeText` and `SetSpellName` exist in Blizzard's source | Medium: test it |
| Loud level | `CROWD_CONTROL` and `isBossOrRoleAura` filters exist. How well Forever's debuffs are flagged is unknown | Low: test it |
| Ignore a debuff by name in combat | Blocked for friendly units, except never-secret spells | Not possible in general |
| Inner Fire in combat | The spell ID rule always allows helpful auras on the player. A key reaches it through the secure `click` type, which clicks the delegate with a release alone | High |
| Inner Fire's time as m:ss | The duration text takes a numeric rule formatter, whose components divide and take remainders. Whether it accepts `%02d` is unknown | Medium: test it |

The Blizzard source checked is the `forever` branch of `Gethe/wow-ui-source` at 1.60.1
(71139), the same build as the installed client. The spell ID rule is
`CanApplyIdentityCandidateFilters` in `Blizzard_AuraContainerUtil.lua`.

Other rules to design around:

- The Weakened Soul fallback would miss one caused by another Priest's shield, and could
  match a different debuff with the same traits.
- Click bindings and secure frames can't change in combat.
- HealBot's notes say that creating or enabling an aura container in combat is a hard
  error. HealWall builds them all beforehand.

## Milestones

| # | Deliverable | Done when |
|---|---|---|
| 0 | **Aura test addon.** Throwaway code that answers the test items above | Each one has a yes or no from a real fight, and the campfire debuff is identified |
| 1 | **Frames.** F1 to F7 | Usable as a group display in a dungeon |
| 2 | **Click healing.** C1 to C7 and D8 | My Priest heals a dungeon with HealBot disabled |
| 3 | **Dispels and Priest auras.** D1 to D7 and A1 to A4, adjusted for what Milestone 0 found | A dungeon with magic and disease debuffs goes well, and I can follow Prayer of Mending |
| 4 | **40-player raids:** my group big, the rest compact | I heal a 40-player raid with my group big and can still heal and dispel the rest |

Milestone 0 comes first because dispels are the riskiest part and the main reason to
build this.

## Success

- A new healer character is set up in under two minutes.
- Every alert in a dungeon is something I could have cured.
- The campfire never shows up.
- I stop using HealBot.

## Technical approach

- Plain Lua with no libraries, like MarketWall.
- Lives in `~/dev/personal/heal-wall-forever`, linked into the game's `AddOns` folder.
- Original code. HealBot and others are references for how the game behaves, not sources
  to copy from.

## Decisions

| Date | Decision |
|---|---|
| December 3, 2026 | No alert sounds in version 1. |
| December 3, 2026 | Version 1 shows Renew, Weakened Soul and Prayer of Mending. |
| December 3, 2026 | Version 1 targets 5 to 10 players. 40-player raids with a focus group come later. |
| December 3, 2026 | The addon is named HealWall. |
| December 3, 2026 | Milestone 0 and Milestone 1 are built in parallel. Milestone 3 waits for Milestone 0's results. |
| December 3, 2026 | Milestone 0 is a separate throwaway addon, HealWallProbe, in its own folder. It writes its results to its own SavedVariables and is deleted when Milestone 3 lands. |
| December 3, 2026 | The probe draws a test bar with the real aura APIs and logs every test it can run by itself. After combat it shows a Yes/No checklist, with an optional note, for the tests that need eyes. |
| December 3, 2026 | Frames have one column of 5 per party group, in role order inside each column, so one secure group header per party group. F5 means tanks first within each group. |
| December 3, 2026 | I hover a bar and click. The action dropdown starts with Target and Menu, then my spells. The rank dropdown starts with Latest rank. |
| December 9, 2026 | A new character gets a starter set from the spells it knows, matching my HealBot Holy setup: Left Flash Heal, Right Prayer of Mending, Middle Greater Heal (or Heal, then Lesser Heal), Button 4 Renew, Button 5 Abolish Disease (or Cure Disease), Shift + Left Flash Heal Rank 1, Shift + Right Prayer of Healing, Shift + Middle Contingency Plan, Shift + Button 5 Dispel Magic, Ctrl + Left Target, Ctrl + Right Menu. Every spell is on Latest rank except Shift + Left; it falls back to Latest rank when the character doesn't know Rank 1. The bindings screen can reset a character to this set, and does nothing until the spellbook has been read. |
| December 10, 2026 | Each talent spec (spec 1 and spec 2) has its own click bindings, and HealWall switches to them when I change spec, as HealBot does. Bindings saved before this move to the spec active at the first login after the update; a spec with no bindings gets the starter set. The bindings screen edits the active spec, names it at the top, such as "Clicks for Holy (spec 2)", and Reset replaces only that spec's bindings. |
| December 10, 2026 | Group pets show under their own group's players, on bars as wide as a player's and half as tall, so I can follow a Prayer of Mending that jumps to a pet and heal it. A pet bar shows its health in a softer shade of its owner's class color, its name then its owner's, Prayer of Mending with charges on the left and one curable debuff with its cure label on the right, and fades out of range. It has no Renew, Weakened Soul, mana, Loud edge or debuff name. Clicks work on it as on a player's bar, and Target and Menu act on the pet. With no pets out, the columns look as before. |
| December 10, 2026 | Health and mana bars are solid colors, not shaded. Past the end of each health bar (players' and pets'), HealWall draws heals on the way: my own in bright green, then other healers' in darker green, so I can avoid overhealing. Together they may run up to 5% of the bar past full health, as Blizzard's raid frames allow, so overheal shows. The amounts come from the game's heal prediction, which keeps them secret in combat, so HealWall draws them without reading them. Mana bars show no prediction. |
| December 10, 2026 | A small red corner at the top right of a player's or pet's bar shows that a monster is attacking them, so I can see who to heal at a glance. It shows while the game says they are tanking, not for high threat alone. Nothing else on the bar changes. The game may keep threat secret, so HealWall has the game draw the corner without reading the value. |
| December 10, 2026 | Hovering a player's or pet's bar shows a click tooltip beside the HealWall frame, on whichever side has room, so it never covers the bars. It is titled with the player's name and lists every click bound for the active spec, grouped Plain, Shift, Ctrl and Alt (only groups with clicks), in button order: the spell's icon, the button, the spell and the rank it casts, "Rank 7 (latest)" for Latest rank or "Rank 1" for a fixed rank. Spells without ranks show none, Target and Menu show no icon or rank, and a spell the character doesn't know says "Not known". The group of the modifier held (Plain with none) is highlighted, following Shift, Ctrl and Alt as they change. It works in combat and leaves the bars' clicks untouched; a debuff icon still shows its own tooltip. A setting, on by default, turns it off for the account. |
| December 11, 2026 | The blue "HealWall: drag to move" bar is gone. A thin, see-through ring, 4 pixels wide, sits just outside the whole display, every filled column and its pets included, and follows it as groups and pets fill or empty, in combat too. It shows only while the pointer is over HealWall, faint black at rest and lighter white with a move cursor when the pointer is on it. Dragging the ring, or the thin gaps between bars inside it, moves HealWall, as the blue bar did: not in combat, keeping the saved position. Clicks on bars still cast. Locked, the ring never shows and nothing drags. Right-clicking the minimap's "HW" button locks or unlocks the frame, says "HealWall locked" or "HealWall unlocked" in chat, and its tooltip says which a right-click will do; the settings checkbox shows the change the next time the panel opens. |
| December 3, 2026 | The bindings screen has a tab for each modifier (Plain, Shift, Ctrl, Alt), each listing the five buttons. It opens from Esc > Options > AddOns > HealWall and with `/healwall`. |
| December 3, 2026 | Each bar shows up to 3 curable debuff icons, newest first, on its right end. Renew and Weakened Soul sit on the left end, and Prayer of Mending has its own spot. |
| December 3, 2026 | If Forever's crowd-control and boss flags are unreliable, version 1 ships the Quiet level only and D7 moves to later. HealWall doesn't guess what counts as serious. |
| December 3, 2026 | If Weakened Soul can't be filtered by spell ID, HealWall uses HealBot's trait match and accepts its gaps. |
| December 3, 2026 | If a Prayer of Mending that has jumped no longer counts as mine, HealWall shows any Prayer of Mending. |
| December 3, 2026 | The CurseForge release setup copies MarketWall's. |
| December 3, 2026 | Each piece of work opens its own pull request into main after review, and I merge it. There is no feature branch. |
| December 11, 2026 | Raids show my own group big on the left (150 × 44 bars, up from 130 × 40, pets 150 × 22) with "Group N (you)" in gold above it, and the other groups beside it on compact 76 × 22 bars (pets 76 × 11), four across and two rows down in group-number order, each labelled "G1" to "G8". In a party or alone only my group shows, at the new size. My group comes from the raid roster; moved in combat, the big panel switches when combat ends. Compact bars show health, a 2-pixel mana strip, incoming heals, a 6-pixel aggro corner, range fade, dead and offline, a name cut to fit, Renew and Prayer of Mending as green and gold squares, and the newest curable debuff as a 9-pixel icon bordered by type, without cure label, Loud edge, times or charges. Both sizes take the same clicks and show the click tooltip; the drag ring goes around the whole layout. A focus picker (Tanks, another group) is left for later. |
| December 11, 2026 | Curable debuffs show in bright colors HealWall picks for each type, which the game paints since the type is secret in combat: Magic bright blue (#2e8bff), Disease bright amber (#ffa31a), Curse purple (#b04cff) and Poison green (#3ddc3d) for classes that cure them. Every curable debuff lights the edge of a player's health bar, leaving the mana strip below it showing, in the newest one's color: on big bars a 3-pixel band all round the inside with a 1-pixel black keyline inside it, so the color shows on any class color; on compact bars 2 pixels and the keyline. Pet bars, half as tall, light no edge. Loud debuffs keep their pulse and get a thicker edge, 4 pixels and the keyline. Icon borders stay 2 pixels on big bars and 1 on compact ones, so the icons keep their size, each in its own type's color. The labels move inside the edge: a big bar's name starts 4 pixels down, with the debuff name and status lines under it moved down to match, and a compact bar's name and status sit 3 pixels in, in 7-point text. The edges draw over the health and heal bars and under the aggro corner and the icons, and clicks pass through them. The debuff name stays white: the game can't tint text by dispel type. |
| December 11, 2026 | A small round "HW" button on the minimap's edge, styled like the game's own, opens HealWall's settings, the same as `/healwall`. Hovering it glows and says what it does. Dragging slides it around the edge; it starts lower left and its place is saved for every character. Right-click locks or unlocks the frame (see the drag ring row). |
| December 11, 2026 | The bars were too big, so they shrink: my group's bars to 130 × 40 (pets 130 × 20) and the compact bars to 66 × 20 (pets 66 × 10). The gaps stay as they were: 8 pixels between my column and the compact columns, 3 between compact columns, and the same row and label gaps; everything placed from the sizes follows them, and the Scale slider still scales it all. To fit the shorter compact bar, its debuff icon is 8 pixels (was 9), its Renew and Prayer of Mending squares 6 and 7 (were 7 and 8), and a big bar's debuff name box is 8 pixels tall (was 9), so none of them overlap. |
| December 12, 2026 | The settings panel says whose settings each part changes: "Frame" is shared by all my characters, and "Clicks" is only for the character I'm on. One set of clicks now works in both talent specs, replacing the December 10 rule that each spec always has its own. Ticking "Use different clicks for each spec" gives each spec its own copy to change from there; the panel then shows both specs, marks the one in use and edits only that one, since the spellbook lists only its spells. Unticking asks first, then uses the active spec's clicks in both. Clicks saved earlier are kept: two specs with different clicks start separate, and anything else starts shared. Specs are named by their main talent tree, "Spec 1" or "Spec 2" without one, and "Holy (spec 1)" and "Holy (spec 2)" when both have the same. A character with only one spec sees nothing about specs. With shared clicks, a click whose spell the current spec doesn't know does nothing. |
| December 13, 2026 | Missing buffs are in scope, for Priests. Icons in a thin red outline sit where the status line goes on players' bars, big and compact, and let clicks through. They are 13 pixels on big bars, outline included, and 7 on compact ones; when a player also has a curable debuff out of combat, its name draws over the top of the big bar's icons. Above the display's top left, a gold-edged button as wide as a big bar names the next buff and its target, "Fortitude, on Yolo", over a tile for each missing buff with its count, players out of range included. It checks again twice a second while something is missing, and otherwise only when a buff is about to drop under 2 minutes. Buffs are matched by the spell IDs of every rank and prayer in the Forever client, not by name, because Shadow Protection Potions leave an aura with the same name as the spell. Buffs are secret in combat, encounters and PvP matches, so HealWall asks the game first and reads nothing then. The game hides and disarms the button as combat starts, since HealWall can't change it there. The button casts single-player spells at the highest known rank and acts as the key or mouse button goes down, since the mouse wheel has no release, so one press is one cast whatever the game's key-down setting. The display can no longer be dragged so high that the button would leave the screen. The Buffs page is under HealWall's in the settings, and unticked buffs are saved per character for both specs. |
| December 16, 2026 | A "Raid groups" choice in the Frame section, shared by all my characters, puts the raid's other groups "Right of my group", as before and by default, or "Left of my group". On the left they mirror: G1 (or the first other group) sits nearest my column and the rest run leftward, with the second row still under the first. My column stays put when the side changes, and the raid groups grow away from it, unless near a screen edge the clamp has to move the display, my column with it, to keep every raid group on screen. The drag ring, the gaps that drag and the click tooltip's placement follow the whole layout on either side. The missing-buff button stays above my column, which is the display's top left on the right side and its top right on the left, and the screen keeps room for my column and that button. In a raid on the left side it also keeps room for the raid groups' first row, so HealWall can't be dragged, or sit, where they would leave the screen; out of a raid that room goes. Like every layout change, switching waits until combat ends. Outside a raid nothing changes. The two radio buttons sit on one line after "Raid groups:", so the settings page still fits without scrolling. |
| December 16, 2026 | Inner Fire is kept up in combat, encounters and battlegrounds. Auras are secret there, so out of combat nothing changes, and in combat the buff button gives its place to an Inner Fire button that always casts the highest known rank on me. The game itself covers it while Inner Fire is up, with a grey face and the time left as m:ss. The mockup wanted a click on the cover to do nothing, but the game forces its aura buttons to pass clicks through (the `AlwaysPropagateInput` aspect), so a click recasts Inner Fire while it's up. I chose to keep it that way rather than make the button key-only in combat, which would have made the red "click to cast" button unclickable too. The "Cast next missing buff" key switches in combat to clicking the Inner Fire button, on me even if the button last named someone who has left, so it casts Inner Fire either way. Only buffs on me can work like this, since in combat HealWall can't count or choose players and the button can't change its spell; Inner Fire is the only one. The Buffs page's first section is now "Out of combat", and a second, "In combat too", has Inner Fire ticked by default, saved per character. Out of combat while the game keeps auras secret, such as a battleground before the gates open, neither button shows. |
| December 16, 2026 | Consumable reminders, K1 to K6, for every class. The row sits 6 pixels above the display, with 22-pixel icons 3 apart, and the missing-buff button and tiles move up to sit on it, so the screen keeps 83 pixels above my column (28 for a class without buffs). A full row is 200 pixels wide, badge included, so the screen also keeps 70 pixels right of my column, and no reminder can be dragged off the right edge. Icons are secure buttons in a holder the game hides in combat; each acts as the click is released whatever the game's "cast on key down" setting, which would otherwise make an addon's button act only on the press. HealWall sets their items only out of combat, deferring any change until it ends, and hides and disarms them while auras are secret. A buff is read with `C_UnitAuras.GetPlayerAuraBySpellID` and the oil with `C_Item.GetWeaponEnchantInfo` on the main hand. A click uses the item with the secure "item" action, or for the oil a macro, `/use item:20748` then `/use 16`, since the item action can't pick a slot. It checks again on bag, aura, inventory and roster changes, and on a timer when a buff is about to drop under 2 minutes. Choices are saved per character in `HealWallCharDB.consumables`, by name and context; a character saved before has the defaults. |
| December 17, 2026 | A "Buff button size: Large / Small" choice heads the Buffs page in a "Button" section, shared by all my characters and saved as `HealWallDB.buffButtonSize`, "large" by default, so older saves see no change. Small makes the next-buff button a 26-pixel icon with its target's name beside it, "Yolo" or "Yolo: too far", and the buff's full name in its tooltip; the tiles stay under it. In combat the Inner Fire button is the same icon, glowing red while Inner Fire is missing, and the game's cover is that icon with the time left as m:ss beside it. The glow is a 3-pixel red edge inside the button, with the red border and icon inset within it, so the cover, the button's size, hides it while Inner Fire is up and the screen clamp keeps it on screen. The button's bottom stays where it was, so the tiles, the consumable row and the bars don't move, and the screen keeps 75 pixels above my column instead of 83. Resizing changes a secure holder, so like every layout change it waits until combat ends. The cover is not rebuilt: it is anchored to the Inner Fire button, so it takes its size, and the game lets its time left be bound again, with the new format, out of combat. While auras are secret the game denies HealWall the cover even out of combat, such as in a battleground before the gates open, so the cover's new layout waits until they no longer are. A Small button can't hide while Inner Fire is up to save more room: the game draws the cover only while the buff is present, and offers no secret "shown" value that `SetAlphaFromBoolean` could use to hide the button under it. |
| December 19, 2026 | HealWall's settings move into their own 740 × 500 window, opened and closed by `/healwall` and the minimap's "HW" button, always on the Frame page. It is dark with 1-pixel borders, a soft shadow and one green accent. The header shows the HW logo, "HealWall" and "character · active spec", follows spec changes, and has a close button; dragging it moves the window, which stays on screen and keeps its place for every character (`HealWallDB.settingsLeft` and `settingsTop`; the middle of the screen until first dragged). Escape closes it. A list on the left switches between Frame, Clicks, Buffs (only for a class with buffs) and Consumables, and each page reads the saved settings as it shows, and again on a spec, talent or spell change while open. Settings sit on cards, each with a chip saying "All characters" or "Only <character>": Frame's Layout and Behaviour, the Buffs page's Button, and the rest per character as before. Segmented switches replace the radio buttons (Raid groups Left / Right, Buff button size Large / Small) and the modifier tabs (Plain, Shift, Ctrl, Alt, each with how many of its clicks are bound); the spec marks are a switch that takes no clicks. A consumable's cost shows as one to three dots. The footer says "Out of combat · changes apply now" with a green dot or "In combat · changes apply when combat ends" with an amber one. Every setting keeps its behaviour, saved variable and scope. Esc > Options > AddOns > HealWall keeps one page that points to the window, with a button that closes the options and opens it; the Buffs and Consumables pages under it are gone. The window has no resizing and shows no version. |
| December 20, 2026 | Each tile under the buff button casts its own buff, so I can skip one, such as Divine Spirit when I can't afford it. A tile picks its player as the button does, limited to that buff: me first, then my group, then the rest, skipping anyone out of range and putting anyone whose last cast failed behind the others; its own failed cast counts too. With nobody in range it fades, its icon dimmed and count grey, and casts nothing. Hovering it shows "Divine Spirit on Yolo" (or "on you") with "Click: cast it now", or "Divine Spirit: Yolo is too far". Tiles are secure buttons on the next-buff button, so they hide with it when nothing is missing or auras are secret, and with its holder in combat; HealWall arms them only out of combat. Each acts on the release, whatever the game's "cast on key down" setting. The gold tile still marks the button's next buff, and the button, its key and the Inner Fire button are unchanged. |
| December 20, 2026 | Prayers, B15 and B16. The Forever client's data (1.60.1.71427) shows that the castable Prayers, Prayer of Fortitude 21562 and 21564, Prayer of Spirit 27681 and Prayer of Shadow Protection 27683, buff every party and raid member within 100 yd of the caster (implicit target 56, radius 100 yd, cast range 40 yd), not the target's group. 450086, also named Prayer of Fortitude, buffs allies within 20 yd (implicit target 30) and is no priest's spell, so it can't be cast; HealWall only recognises its aura. So "need it" counts everyone alive, online and seen by the client who misses the buff, across the whole party or raid, with Divine Spirit only for those with mana, and the Prayer is cast on me. The highest known rank is cast when the choice allows it and the bags hold its candle: a Holy Candle (17028) for Prayer of Fortitude rank 1, a Sacred Candle (17029) for the rest; the candles are counted again on every bag change. The button then names the Prayer, with "<n> need it" ("×<n>" when Small); the tile shows a gold G over its icon's bottom right corner, so it stays inside the tile whatever the count, and its tooltip reads "Prayer of Fortitude on everyone near you", "<n> need it · saves <mana> mana" from the game's spell costs (left out without them) and "Uses 1 Sacred Candle (<k> left)". Without the candle the single buff is cast and the tooltip adds "No Sacred Candles: one at a time". So that a Prayer I can't cast doesn't stick, the single buff is also cast while `C_Spell.IsSpellUsable` says I lack the power for the Prayer ("Not enough mana for the Prayer: one at a time"), and for 5 seconds after a Prayer from the button or a tile fails ("The Prayer just failed: one at a time"); a failed Prayer blames no player. A "Group buffs" card on the Buffs page, only for a class with Prayers, holds "Use a Prayer when: Never / 3+ need it / 4+ / Everyone", saved per character as `HealWallCharDB.prayerWhen` ("three" by default), with "Prayers use a Sacred Candle. You have N." under it, or "Prayers use Holy and Sacred Candles. You have 3 and 14." when the known Prayers use both. Like everything here, it is chosen only out of combat. |
| December 21, 2026 | The click tooltip, C8. A "Tooltip goes: Beside the frame / Where tooltips go" switch sits under the tooltip checkbox in the Frame page's Behaviour card, shared by all my characters and saved as `HealWallDB.clickTooltipPlace`, "beside" by default, so older saves see no change; it dims while the tooltip is off. "Where tooltips go" anchors the tooltip as the Forever client's `GameTooltip_SetDefaultAnchor` does: at the corner of `GameTooltipDefaultContainer` (bottom right, 9 pixels in and 85 up, above the action bars) nearest its anchor, so it follows Edit Mode. Under the name the tooltip says "Level 60 Priest", "??" for a level the game hides, then the zone in light blue: from the raid roster in a raid, `GetRealZoneText` for me, and in a party from `C_Map.GetBestMapForUnit`, which answers only for the player and party members; it is left out when unknown. A pet shows its creature family, such as Wolf, else its type, such as Demon, and no zone. A class, family, type, raid index or roster zone the game keeps secret is left out rather than read. Focus joins Target and Menu as a click action, after Target in the Spell dropdown, saved as `{ action = "focus" }` and set as the secure type "focus", which the client's `SECURE_ACTIONS.focus` turns into `FocusUnit`. |
| December 21, 2026 | The Clicks page's dropdowns and questions are HealWall's own, replacing Blizzard's gold dropdowns and pop-ups. A dropdown is a flat dark button with a thin border, the chosen entry's icon and text and a small arrow; its border turns green while pointed at or open. Its list opens under it, above the settings window, as a dark panel with a green border and a shadow, scrolling with the mouse wheel past 400 pixels. The chosen entry has a green bar on its left and brighter text. The Spell list is None, Target, Focus and Menu, a line, a "SPELLS" header, then my spells with their icons; Target, Focus and Menu have icons of their own. The Rank list is Latest, a line, then the ranks. A list closes on a choice, on Escape, on a click anywhere else and when the window hides, and only one is open at a time. The two questions, "Use your Holy clicks in both specs?" with "Your Discipline clicks will be replaced." under it, and "Replace your Holy clicks with the starter set?", open as a small dialog over the settings window, which dims and takes no clicks while it shows: Yes or Enter goes ahead, No or Escape doesn't. A question closes when the spec changes or the window hides. Escape closes only the list or question on top, not the window, and while either is open it takes the keyboard. What the controls save, and when, is unchanged. The "Open HealWall settings" button on Blizzard's AddOns page stays Blizzard's. |
| December 21, 2026 | Raid group buffs, B17 to B19. Each other group's tiles sit beside its label at a compact size, 16 × 10 with a one-digit count and no "×", so Fortitude, Spirit and Shadow Protection fit past "G8" in a 66-pixel column; Inner Fire, mine alone, never shows there. A group's tile casts its Prayer by that group's count, though the Prayer reaches the whole raid within 100 yd. The button's Prayer counts everyone in my chosen groups and my own. Only the labels of unchosen groups fade, not their bars, which I still heal. The settings window grows to 610 pixels tall for the new card. |
| December 22, 2026 | The click tooltip shows health and mana. Under the level, class and zone and above the clicks, a green "Health" row gives current / max and the percentage, and a blue "Mana" row does the same for a unit with mana: a player of a class whose bar shows the mana strip (so not a warrior or rogue), or a pet whose main power is mana (`UnitPowerType`), such as a warlock's imp. Rage, energy and focus are left out. A dead, ghost or offline unit shows "Dead", "Ghost" or "Offline", as its bar does, on the Health row, with no Mana row. The rows follow `UNIT_HEALTH`, `UNIT_MAXHEALTH`, `UNIT_POWER_UPDATE` and `UNIT_MAXPOWER` for the hovered unit while the tooltip shows, laying the tooltip out again so its height and the clicks below follow a unit that dies or a mana row that appears; it stops listening when the tooltip hides. Both placements show the rows. The Forever client's data (branch `forever`) says `UnitHealth` and `UnitHealthPercent` return secrets, and `UnitHealthMax`, `UnitPower` and `UnitPowerMax` can be, in combat or on addon-restricted maps. So the values go straight into `SetFormattedText` (`SecretArguments = "AllowedWhenTainted"`) with no arithmetic, comparison or concatenation, and `BreakUpLargeNumbers` (also `AllowedWhenTainted`) puts in the thousands separators. The percentage is `UnitHealthPercent` or `UnitPowerPercent` evaluated against `CurveConstants.ScaleTo100`, never a division of ours. |
| December 22, 2026 | Raid layouts. The Frame page's Layout card gets two switches under "Other raid groups go" (renamed from "Raid groups"): "Raids of 10 or fewer: My group big / Both big" and "Bigger raids: My group big / All big", both "My group big" by default, so older saves see no change. Big shows every other group at my group's size, four to a row with mine first, mirrored on the left side; the screen then keeps room for the big first row on the left. The raid's player count from `GetNumGroupMembers` decides which choice applies. HealWall builds a big column for each other group beside its compact one and switches which shows the raid, out of combat, rather than resizing bars, so a bar's parts always match its size. A big column's group tiles keep the compact style, which fits beside its label. My group's bars, which the button always buffs, are now those in no other group's column rather than the big ones. |
| December 23, 2026 | HealWall aims to be the cheapest healer frame on Forever, and anyone can check it. `/healwall perf` prints three lines to chat with HealWall's green prefix, from the game's add-on profiler (`C_AddOnProfiler`, whose times are in milliseconds): HealWall's average time a frame now (`RecentAverageTime`, the last 60 frames), this session (`SessionAverageTime`) and in the last boss fight (`EncounterAverageTime`, left out before one); its slowest frame (`PeakTime`) and frames over 1 ms (`CountTimeOver1Ms`); and the three busiest other add-ons this session with their ms a frame (`GetTopKAddOnsForMetric`, HealWall left out). With the profiler off or missing it prints one line saying so. `/healwall` alone still opens the settings. In the checks, a benchmark spec replays a 40-player raid as a priest, in both raid layouts, and fails `make check` if any work's game calls, Lua bytes allocated or OnUpdate handlers rise above their limits, set from measured numbers with no slack. |
| December 28, 2026 | Raid roles. A player's bar, big or compact, shows a small dim white "T" right after a tank's name and "H" after a healer's (55% white, a little smaller than the name); DPS, no role and pets show none. The role is `UnitGroupRolesAssigned`, and the raid roster's `MAINTANK` mark (10th return of `GetRaidRosterInfo`, as Blizzard's `UnitFrameUtil.lua` reads it) counts as tank. Both are left out while secret (`SecretWhenUnitIdentityRestricted`). The letter is its own font string after the name, which is as wide as its text up to the room the letter leaves, so a long name is cut and the letter stays whole; a secret name is not measured and takes that room. Roles update on `PLAYER_ROLES_ASSIGNED`, registered once for the display, and on every roster update and unit change. The click tooltip's class line ends "· Tank", "· Healer" or "· DPS". No setting. |
| December 29, 2026 | One buff button for the whole raid; B1, B14, B15 and B17 to B19 revised. A Forever Prayer cast in a raid buffs the whole raid, not only my group, so the tiles beside each other group's label go, in every layout, and with them "My raid groups": its Buffs page card, `HealWallCharDB.raidGroups` and the label fade. The button and its tiles count every member shown, so the whole raid in a raid, and the Prayer threshold counts everyone in the raid who misses the buff. The Large button reads "<n> in the raid need it" in a raid and "<n> need it" outside one. A single cast goes to me, then my group, then the other groups in group order, skipping anyone out of range. A `raidGroups` already saved is left in place and read by nothing. The Buffs page's cards below Group buffs move up. A 40-player buff refresh now costs 235 game calls with everyone buffed and 253 with one missing, down from 278 and 297. |
| December 30, 2026 | Prayers that need no candle; B15 and B16 revised. With the "no reagents" legacy point a Prayer needs no candle and costs about twice the single buff, so "Use a Prayer when" becomes Never / 2+ need it / 3+ / Always: a Prayer from 2, 3 or 1 who miss the buff. 3+ stays the default, and a character saved on the old "four" or "everyone", or any unknown value, reads as 3+ where the choice is read; nothing is rewritten. The choice and the candle count under it move to the top of the Buffs page's Out of combat card, above the buff checkboxes, and the Group buffs card goes. When the bags hold none of the Prayer's candle, HealWall asks `C_Spell.IsSpellUsable` (its results are never secret: SpellDocumentation.lua gives them no secret flag). Usable, or unusable only for lack of mana, means the Prayer needs no candle: it is cast with no candle warning, and its tooltip leaves out "Uses 1 Sacred Candle (<k> left)". Low mana still casts the single buff, as before. Without the point the game says it is unusable, and the red "No Sacred Candles: one at a time" and single casts stay. The benchmark's numbers are unchanged. |
| January 1, 2027 | Shield and Weakened Soul on small bars. A priest's compact player bars, in All small and in the raid groups beside My group big, add two 6-pixel squares: a white one with a blue-grey border, 1 pixel before the Renew square in the top corner, while anyone's Power Word: Shield is on the unit, and a dark red one, 1 pixel before the debuff icon in the bottom corner, while my Weakened Soul is. The shield rule is `HELPFUL` with the ten ranks priests learn (17, 592, 600, 3747, 6065, 6066, 10898 to 10901, from SkillLineAbility in build 1.60.1.71427); the other spells of that name are monsters', items' and unlearnable copies. Weakened Soul reuses the big bars' trait rule. The name and role letter stop 1 pixel before the Shield square, 7 pixels sooner, and the status text 1 pixel before the Weakened Soul square. Big bars, pet bars and other classes' bars don't change. The benchmark's numbers are unchanged. |
| January 1, 2027 | Consumables by spec; K3 and K6 revised, K7 added. The Remind me table becomes a row per type (Food, Alcohol, Elixir ×3, Flask, Weapon oil, Mana potion, Healing potion), each with a pull-down of its type's items and their cost dots, best and cheaper, plus None, and Solo, Group and Raid boxes. "Well Fed" becomes the Food row's "Any buff food", which works as before. Elixirs stack, so three rows pick from every elixir; one picked twice reminds once. Potion counts go with the row, whichever potion it picks. Each spec group keeps its rows in `HealWallCharDB.consumablesBySpec[group]`, each `{ type, item, contexts }` with `item` nil for None; the reminders and the row above the display follow the spec in use, read as the clicks read it, and a spec change in combat applies when combat ends. A "Consumables for: Holy · in use / Shadow" switch on a Spec card above the table picks which list the page edits, and the Remind me chip names it; a character with one spec has no Spec card. The first time the rows are read, both groups are filled from `HealWallCharDB.consumables` and the old defaults, so nothing ticked is lost; the old table stays saved. Every new item and its buff or enchant is checked in the same Forever build. The row above the display holds up to nine icons, so it is 225 pixels wide and the screen keeps 95 pixels right of my column, not 70. The benchmark's GROUP_ROSTER_UPDATE rises from 2,614 to 2,616 game calls, for the ninth icon's hiding; combat unit events and idle frames are unchanged. |
| January 1, 2027 | Spell alerts; S1 to S6 added. A new Alerts page after Consumables, with an "Alerts for" Spec card like Consumables', lists spells to be told of as they come off cooldown: "Prayer of Mending ready" with its icon, a little above the middle of the screen for 2 seconds, then fading, with a sound on the Master channel. Each row has a spell pull-down of the priest spells I know with a cooldown longer than the global one, a Sound pull-down (None, Chime, Raid warning, Ready check, Alarm), "In combat only" and a remove cross; a new row starts with the Chime and In combat only. "Show a test alert" shows one. The alert sits over the settings window; up to 3 alerts due together stack upward, each shown its full 2 seconds, a 4th replacing the one shown longest; the page holds up to 7 spells, so its Show card stays inside the window. An out of combat cast's cooldown is read again on `SPELL_UPDATE_COOLDOWN`, registered only while one waits, as the game publishes it after the cast's event. The mockup's "Where" setting (above HealWall or the middle of the screen) is dropped: it is always the middle. Since the game makes cooldowns secret in combat, my own successful cast starts one timer: the listed cooldown in combat, the game's out of combat when readable. Each cooldown the game gives out of combat is learned, per character, spec group and rank in `HealWallCharDB.alertCooldownsBySpec[group]`, so talents that shorten one count in combat from the first cast out of combat in that spec; until then the listed cooldown is used. A cooldown reset early in combat still alerts at the usual time. Each alert fires once; a recast restarts it. Saved per character and spec group in `HealWallCharDB.alertsBySpec[group]`, each `{ spell, sound, combatOnly }` with `sound` nil for None, empty at first. Every spell, rank and cooldown, and each sound kit, is checked in the same Forever build. The cast is watched with `RegisterUnitEvent` for "player" alone, and nothing runs while no alert shows, so the benchmark's numbers are unchanged. |
| January 1, 2027 | Above my column on the left side. With the raid groups on the left, in every layout, the buff button, its tiles and the consumable row line up with my column's right edge and grow left, over the raid groups, instead of hanging past the grid to the right in All small. The tiles and the consumables fill from the button's and the row's right edges leftward, the first nearest my column, so the ones shown leave no gap on the right. The row keeps room for a badge's 1-pixel black back past its last icon, on either side, so the clamp holds it on screen: the row is 226 pixels wide, and outside a raid the screen keeps 96 pixels right of my column on the right side, or left of it on the left side. A Small button's label, and its cover's time left, sit left of the icon. With My group big or All big my column is as wide as the button, so only a consumable row wider than it moves. The right side is unchanged. The screen clamp follows: on the left side it keeps no room right of the root, and keeps the row's reach left of my column's right edge, inside the raid groups' room in a raid. A side or layout change re-anchors the secure holders only once combat ends. On compact bars the missing-buff icons move down to the bar's bottom edge, under the name instead of over it. The benchmark's numbers are unchanged. |
| January 2, 2027 | Debuffs that matter; D9 to D13 added, D7 extended. Most fears can't be dispelled at all (Psychic Scream, Intimidating Shout, Bellowing Roar and Death Coil among others, DB2 1.60.1.71427), so `HARMFUL|RAID` never showed them. Crowd control I can't cure now lights a grey (#9aa0a6) edge at the curable edge's width (3 pixels big, 2 compact, plus the keyline), and on big bars its icon in a 2-pixel grey border with its time left, in the same row right after the curable icons (an aura group of its own, so a curable debuff never hides it), and its name on the status line, over a Whole-bar color. Its rule is `HARMFUL|CROWD_CONTROL|!RAID`: Forever's filter strings negate a component with "!" (`AuraUtil.AuraFilterNegationPrefix`), so the game itself leaves out crowd control I can cure, which stays Loud. `isPriorityAura = true` is a third Loud rule (`HARMFUL|RAID`), and with `HARMFUL|!RAID|!CROWD_CONTROL` a grey one, edge only: a priority debuff that is crowd control shows once, as crowd control, and only crowd control gets a grey icon and name. The big bars' Debuffs area (130 pixels wide) holds 4 icons, 3 curable and the grey one, 62 pixels; the grey name runs from after Prayer of Mending to the row's left, 28 pixels, while the status text keeps its 44, since a dead or offline player shows no icons. Every rule keeps the 1-hour `maxDuration`, and none filters a friend's debuff by spell ID. Compact bars get the three Loud spots: a 3-pixel edge and keyline with the big bars' one pulse; their one debuff icon stays, and their grey mark is the edge alone. A Frame-page switch, "Show curable debuffs as: Edge / Whole bar", for all my characters, saved as `HealWallDB.curableDebuffLook`, "edge" by default, so older saves see no change: Whole bar colors the health fill in the debuff's type color instead of lighting the curable edge, on big and compact bars. Both looks are built on every bar, the edge in the curable edge's spot and the color in a spot of its own under the grey and mind-control edges, which still frame the bar, and the switch shows one, after combat when changed in combat. The incoming heals are drawn over the grey and mind-control edges and under the curable and Loud edges, so a heal reaching the bar's end shows whole; the names and status move to a frame of their own over the color, and Loud edges, the aggro corner and the other marks stay on top. A player under mind control gets a magenta (#8a1f5c) edge at the curable width and an "MC" tag at the status line, over a Whole-bar color, their alpha set by `SetAlphaFromBoolean(UnitIsCharmed(unit), 1, 0)`, since the answer may be secret (`SecretWhenUnitPossessionRestricted`) and `SetShown` refuses secrets from addons. It follows `UNIT_FLAGS` and `UNIT_FACTION`, which Forever's aura containers and party frames watch for this change (`Blizzard_AuraContainerUtil.lua`, `PartyMemberFrame.lua`) and which carry a raid or party unit token, and the roster refresh: 3 game calls a bar each time. Pets get no mark. The marks rank curable Loud, then curable, then mind control, then grey, by frame level, in `Layout.lua`. |
