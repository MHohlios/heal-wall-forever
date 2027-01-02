# HealWall

A small click-healing addon for World of Warcraft: Forever. It aims to need almost no setup
and to ask for attention only when the healer can do something.

**Status:** Milestone 4, 40-player raids. One bar per group member, tanks first, then
healers. Your own group is one column of big bars; in a raid the other groups sit beside it,
on its right or its left as you choose, on compact bars, four groups across and two rows down. Hover a bar and click, plain or with Shift,
Ctrl or Alt, to cast the bound spell on that player, or to target, focus or open the menu on
them. While you hover, a tooltip beside the frame, or where the game puts its own tooltips,
gives the player's level, class and zone, their health and mana as numbers and a percentage, and lists what each click does, highlighting the
modifier you hold. `/healwall`, or the
"HW" button on the minimap, opens HealWall's own settings window, with pages for the Frame (lock,
the click tooltip and where it goes, the raid groups' side and layout, and scale), Clicks, Buffs, Consumables and Alerts. Each card in it
says whether it applies to all your characters or only this one, and the footer says whether
changes apply now or once combat ends. `/healwall perf` prints HealWall's own time a frame from
the game's add-on profiler (now, this session and the last boss fight), its slowest frame and
the three busiest other add-ons, so you can check what it costs. On the Clicks page, each button's Spell and Rank are
HealWall's own dropdowns, and resetting or sharing clicks asks Yes or No in a small dialog
over the window. Drag the window by its header; Escape closes it, or only the open list or
question.
Esc > Options > AddOns > HealWall has a button that opens it too. Drag the minimap button to move it
around the minimap, and right-click it to lock or unlock the frame. Drag the thin ring that
shows around the frame while you point at it to move HealWall. Your
clicks are saved per character and work in both talent specs, unless you tick "Use different
clicks for each spec" to give each its own. See [PRD.md](PRD.md) for the requirements and
milestones.

Health bars use muted class colors, so low health and debuffs stand out.

Each big bar, in your own group, shows up to 3 debuffs you can cure, newest on the right,
each labelled with the click that cures it and bordered in its type's color: bright blue
for magic, amber for disease, purple for curse and green for poison. Any debuff you can cure
also lights the bar's edge in the newest one's color, with a thin black line inside so it
shows on every class color. Crowd-control, boss and the game's own priority debuffs light a
thicker edge that pulses once. Crowd control you can't cure, such as a fear, and priority
debuffs you can't cure light a grey edge instead, and on big bars crowd control also shows
its icon in a grey border after the curable icons and its name on the status line: heal through it. A friend under mind control gets a magenta edge and an "MC" tag; Dispel
Magic frees them. When several apply, the thick edge wins, then the curable one, then mind
control, then grey. A Priest also sees their own Renew, Weakened Soul and any Prayer of
Mending on the left.

Tanks, the raid leader's Main Tanks included, get a small dim "T" after their name and healers an "H", on big and compact bars; the click tooltip ends the class line with "· Tank", "· Healer" or "· DPS".

Pets show under their group's players on half-height bars. In a raid, the second row of
groups starts under the tallest group above it, pets included, so its labels line up as
pets come and go, in combat too. A big pet bar is named with its
owner, such as "Wolfie (Huntard)", and shows Prayer of Mending and one curable debuff.

A compact bar, for the raid's other groups, shows health, mana, incoming heals, aggro and
range, the name cut to fit, Renew and Prayer of Mending as small green and gold squares,
anyone's Power Word: Shield as a white square before Renew, and the newest debuff you can
cure as a small icon with a thinner lit edge, your Weakened Soul as a red square before
it, but no cure label. Its Loud edge is 3 pixels and pulses once, and its grey and mind
control edges are as thin as the curable one; the grey mark has no icon. A
compact pet bar shows the pet's name, Prayer of Mending and one debuff. Every bar, big or
compact, takes the same clicks. If you're moved to another raid group in combat, the big
column switches to it when combat ends.

The Frame page's Layout card can show the other groups big too, separately for raids of 10
or fewer players ("My group big" or "Both big") and bigger raids ("My group big" or "All
big"), for all your characters. Big, every group shows on bars like your own group's, four
groups to a row with yours first, on the side you chose. HealWall switches layout by itself
as the raid crosses 10 players, once combat ends. Outside a raid nothing changes.
"All small", for either raid size, shows every group compact, yours first with a gold "G6 (you)" label.
With the raid groups on the left, the buff button, its tiles and the consumable row line up
with your column's right edge and grow left, over the raid groups, the consumables filling
from that edge and a Small button's label on its left; on the right they line up with its
left edge.

"Show curable debuffs as" on the same card, for all your characters, picks "Edge", the lit
edge above, or "Whole bar": while a debuff you can cure is on, the health bar takes its
type's color instead of the edge, and a grey or mind control edge still frames the colored
bar, where under the edge it is covered. Heals on the way show over those edges. Names, Loud edges, the "MC" tag and the other marks still show. It starts on Edge, and a change made in combat waits for combat to end.

A Priest also sees missing buffs while out of combat, in a group or alone. A bar shows a small
red-outlined icon for each buff its player misses: Power Word: Fortitude, Divine Spirit (only
on classes with mana), Shadow Protection and, on you, Inner Fire. The button above the frame
casts the next one, on you, then your group, then the rest of the raid, moving on by itself as
people go out of range. Under it, "×5" beside a buff's icon means five players miss it; in a
raid these tiles count the whole raid. Any rank counts, as do the group prayers, and a
buff with under 2 minutes left counts as missing. Click a tile to cast that buff alone on the
next player missing it, in the same order, to skip one you can't afford right now. Its tooltip names whom it casts on; with nobody in range it
fades, says who is too far and does nothing.

When enough people need a buff, the button and its tile cast the Prayer instead: Prayer of
Fortitude, Prayer of Spirit or Prayer of Shadow Protection, your highest known rank, on you. In
WoW: Forever a Prayer buffs every party and raid member within 100 yards of you, whatever their
group, so HealWall counts everyone it can see who misses the buff (only those with mana for
Spirit). The button then reads "Prayer of Fortitude" with "4 need it", or in a raid "31 in the
raid need it" ("×4" when Small), the
tile shows a gold G over its icon's corner, and its tooltip says how much mana the Prayer saves
and how many candles you have left. A Prayer costs a candle: a Holy Candle for Prayer of
Fortitude rank 1, a Sacred Candle for the rest. Without one, HealWall asks the game whether the
Prayer can be cast anyway, as it can with the "no reagents" legacy point; if so it casts the Prayer
and the tooltip leaves the candles out. Otherwise HealWall casts the single buff and
the tooltip says "No Sacred Candles: one at a time". It does the same, saying why, while you lack
the mana for the Prayer and for a few seconds after a Prayer fails. "Use a Prayer when" on the
Buffs page chooses Never, 2+ need it, 3+ (the default) or Always (whenever anyone needs it), for
this character.
To cast from a key or the mouse wheel, set "Cast next missing buff" in Options > Keybindings.
The Buffs page in HealWall's settings turns off the buffs you don't want to keep up.
The game hides buffs from addons in combat, boss encounters and battlegrounds, so none of this
shows there.

In combat, the button becomes an Inner Fire button instead. While Inner Fire is missing it is
red and says "missing: click to cast"; a click or the "Cast next missing buff" key casts your
highest rank on you. While it is up the button turns grey with the time left, and a click or
the key still recasts it. That is a deliberate choice: the game passes clicks through its buff
icons, and the only way to stop a click while Inner Fire is up would also stop the red button
taking clicks. Untick Inner Fire under "In combat too" on the Buffs page to turn this off.

"Buff button size" at the top of the Buffs page makes both buttons Large, as wide as a bar and
the default, or Small, a single icon with a short label beside it: whom it casts on out of
combat, such as "Yolo" or "Yolo: too far", or "×4" when the next cast is a Prayer, with the
buff's or Prayer's name in its tooltip, and in combat
the time Inner Fire has left. A Small Inner Fire button glows red while Inner Fire is missing.
The choice is shared by all your characters, and a change made in combat applies when it ends.

Every class also gets consumable reminders, out of combat, in a row of small icons just above
the frame, under the buff button. HealWall checks whether you're alone, in a party or in a raid
and shows the consumables you want there and lack. A red icon is a buff on you that's missing
or has under 2 minutes left: click it to eat, drink or apply one from your bags. Any buff food
eats the best buff food you carry and are high enough level for, and a weapon oil goes on your
main hand. A grey icon with "0" means you have none. An orange icon with "3/5" is a potion
you carry fewer of than you want; clicking it does nothing. Hover an icon for its name and
how many you carry.

The Consumables page in HealWall's settings has a row for each type: Food, Alcohol, three
Elixirs (they stack), Flask, Weapon oil, Mana potion and Healing potion. Each row's pull-down
picks which item you want, cheaper ones included, or None, with Solo, Group and Raid boxes
beside it. An elixir picked twice reminds you once. Each spec keeps its own list, for this
character: the reminders follow the spec you're in, and "Consumables for" at the top picks
which spec's list you're editing. By default both specs remind you of food everywhere, mana
potions in groups and raids, and the pricier elixirs, rum and mana oil only in raids.

Priests can ask for spell alerts. As a spell you cast comes off cooldown, "Prayer of Mending
ready" shows with its icon a little above the middle of the screen for 2 seconds, with a
sound; up to three ready together show one above the other. On the Alerts page, "+ Add a spell"
adds one of the spells you know with a cooldown, up to 7;
each row has a pull-down for the spell and one for the sound (None, Chime, Raid warning,
Ready check or Alarm, played even with effects turned down), and "In combat only", ticked
at first. "Show a test alert" shows one. Each spec keeps its own list, for this character,
and "Alerts for" picks which you're editing. Each cooldown alerts once; cast the spell
again for the next. In combat the game hides cooldowns from add-ons, so HealWall counts from
your cast. It learns each spell's real cooldown, talents included, the first time you cast
it out of combat in each spec, and uses the usual cooldown until then. If something resets a cooldown
early in combat, the alert still comes at the usual time.

## Install

Link this repo into the game's AddOns folder so edits here load in game:

```sh
ln -s "$PWD" "/Applications/World of Warcraft/_forever_/Interface/AddOns/HealWall"
```

The Milestone 0 test addon, HealWallProbe, has been removed from this repo. If you linked it,
delete its link too: `rm "/Applications/World of Warcraft/_forever_/Interface/AddOns/HealWallProbe"`.

Saved data lives in `WTF/Account/<account>/SavedVariables/HealWall.lua` (account-wide) and
`WTF/Account/<account>/<realm>/<character>/SavedVariables/HealWall.lua` (per character),
and is not tracked here.

## Development

The checks run outside the game. Nix provides Lua 5.1 (the game's version), luacheck
and busted:

```sh
nix develop --command make check
```

With direnv, `direnv allow` once and then run `make check` directly. `make lint` and
`make test` run each half alone. `make package-check` lists the files a release would
package.

- `.luacheckrc` lists the WoW globals the addon uses; add new ones there.
- `Bindings.xml` adds the key binding. The game loads it by name, so it isn't in the TOC.
- `spec/` holds the busted tests. `spec/helpers/addon.lua` stubs just enough WoW API to
  load every file in `HealWall.toc`, in order, and returns the addon's namespace. A spec
  can fire events through it, such as `PLAYER_LOGIN`, to smoke-test the real files. It
  also counts every call HealWall makes to the stubbed API and widgets.
- `spec/benchmark_spec.lua` guards performance. It builds a priest's display in a 40-player
  raid, in each raid layout, replays combat events, roster and buff changes, idle frames and
  a hovered bar, and fails if the game calls, Lua bytes allocated or OnUpdate handlers of any
  of them rise above its limits. The counts are exact, so lower a limit when a change makes
  the work cheaper. `make bench` prints the numbers.
- The tests cover logic only. The in-game check is still the real test for each change.

## Releasing

Releases are made in the GitHub UI. Draft a new release with a new tag on `main`, write
the release notes for players and publish. The release workflow then builds the addon and
uploads it to CurseForge, which shows the release's text as the file's changelog. It needs
the CurseForge API token as the `CF_API_KEY` repository secret.

A tag containing `alpha` or `beta`, such as `v1.0.0-beta1`, is uploaded as that file type,
and any other tag as a release.

## License

[MIT](LICENSE)
