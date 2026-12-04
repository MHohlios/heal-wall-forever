# HealWallProbe

A throwaway test addon for HealWall Milestone 0. It answers the PRD's "test it" questions
from real fights and is deleted when Milestone 3 lands. It never ships: `.pkgmeta` leaves it
out of the HealWall package.

## Install

Link it into the AddOns folder next to HealWall, then enable it on the character select
screen:

```sh
ln -s ~/dev/personal/heal-wall-forever/HealWallProbe \
  "/Applications/World of Warcraft/_forever_/Interface/AddOns/HealWallProbe"
```

Results are saved when you log out or `/reload`, in
`WTF/Account/<account>/SavedVariables/HealWallProbe.lua` (`HealWallProbeDB`).

## What you see

A small stack of test bars, one for you and one for each party member, with
"HealWallProbe (drag here)" above them. Left-click a bar to target that player.

| Spot on the bar | What it shows |
|---|---|
| Left, tagged `R` | My Renew, with time left |
| Left, tagged `ID` | Weakened Soul, matched by spell ID |
| Left, tagged `T` | Weakened Soul, matched by traits (no Magic, Curse, Disease, Poison, Bleed or Enrage type, 15 s or less, mine, not boss/role) |
| Top middle, large | Anyone's Prayer of Mending, with charges; flashes when it appears on a bar |
| Top middle, small `M` | Prayer of Mending that counts as mine |
| Right end | Up to 3 debuffs I can cure (`HARMFUL\|RAID`), with type border, cure label (`5` disease, `S5` magic) and time left; the first one's name at the bottom of the bar |
| Below, `CC` row | Curable crowd-control debuffs |
| Below, `B` row | Curable boss or role debuffs |

To the right, **Role order** shows a secure party header sorted by assigned role.

After each fight a checklist opens with the visual tests that fight touched. Click Yes or
No for what you saw and skip anything you didn't notice. Notes are optional; don't type
player names. `/hwprobe` opens the full checklist and prints which tests still have no
result. `/hwprobe camp` records every aura on you (for the campfire test).

## Runs to do

1. **Solo debuff fight** (Priest). Fight something that puts a disease or magic debuff on
   you; Shield and Renew yourself during it. In combat, hover a debuff icon (tooltip) and
   left-click it (does it target you? Clear your target first). Answer the checklist.
2. **Group run.** In a party: set roles if Forever lets you, cast Prayer of Mending on the
   tank and watch it jump, and get shielded by another Priest if one is there. Debuffs that
   are still up after a fight are logged automatically with their flags.
3. **Campfire.** Rest at a campfire until its debuff or buff appears, then type
   `/hwprobe camp` out of combat.

Then `/reload` or log out so the results are written, and check `/hwprobe` for what is
still pending.

## The tests

Automatic tests log themselves out of combat, when the game lets addons read aura details.
Every test has an entry in `HealWallProbeDB.results`: `pending` until it runs, then `yes`,
`no` or `observed` (evidence only, for a person to judge).

| Test | How it is answered |
|---|---|
| `containers_built` | `yes` at login if every container built; turns `no` if any container or aura button fails, even later when its first aura arrives, with the errors in the evidence. A `no` stays in later sessions |
| `auras_secret_in_combat` | First aura change on you in combat: can the addon read it? |
| `pom_shown`, `pom_charges`, `pom_jump_pulse`, `pom_mine_icon` | Checklist |
| `pom_mine_after_jump` | A Prayer of Mending with fewer than 5 charges seen out of combat: is it still marked mine? |
| `ws_never_secret` | At login, from the game's secrecy level for Weakened Soul; `observed` if the game won't say |
| `ws_exact_shown`, `ws_trait_shown`, `ws_trait_wrong` | Checklist |
| `ws_trait_match`, `ws_other_priest` | Weakened Soul seen out of combat, mine or another Priest's: does the trait match catch it? |
| `ws_trait_false_match` | Any other debuff the trait match catches; stays pending if none is ever seen |
| `tooltip_combat`, `click_through`, `cure_label`, `spell_name`, `raid_only_visual` | Checklist |
| `raid_only_dispellable` | Each debuff seen: does `HARMFUL\|RAID` pass it exactly when a known cure matches its type? One mismatch makes it `no`. Priests only |
| `cc_row`, `boss_row` | Checklist |
| `cc_boss_flags` | Each curable debuff seen, with its crowd-control and boss/role flags |
| `campfire` | `/hwprobe camp` |
| `roles_assigned`, `roles_sort` | On joining or changing a group. A `roles_assigned` `yes` stays even if a later group has no roles; a `roles_sort` `no` stays even if a later group happens to show in order |
| `renew_mine` | My Renew seen out of combat: passes `HELPFUL\|PLAYER`, with time left |
| `renew_shown` | Checklist |

`HealWallProbeDB.debuffs` is a journal of every debuff seen, by spell ID, with its dispel
type, duration, flags and secrecy level: the raw material for the long-debuff limit and the
ignore list.

## Not verified in game

This was written and checked outside the game (`make check`: luacheck and busted specs for
the pure rules). Nothing here has been loaded in the client yet. In particular:

- the aura container calls follow Blizzard's 1.60.1 source and HealBot's working use of
  them, but layout, sizes and the flash have never been seen;
- whether Forever's `CustomAuraContainerTemplate`, `SecurePartyHeaderTemplate`,
  `UIPanelButtonTemplate` and `InputBoxTemplate` behave as expected;
- whether `UNIT_SPELLCAST_SUCCEEDED` spell IDs are readable in combat. If not, the
  checklist asks about every visual test after each fight;
- the campfire spell and Prayer of Mending's charge count (5) in Forever.

If `containers_built` is `no`, its evidence holds the error text.
