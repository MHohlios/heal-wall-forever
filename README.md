# HealWall

A small click-healing addon for World of Warcraft: Forever. It aims to need almost no setup
and to ask for attention only when the healer can do something.

**Status:** Milestone 4, 40-player raids. One bar per group member, tanks first, then
healers. Your own group is one column of big bars; in a raid the other groups sit beside it
on compact bars, four groups across and two rows down. Hover a bar and click, plain or with Shift,
Ctrl or Alt, to cast the bound spell on that player. While you hover, a tooltip beside the
frame lists what each click casts, highlighting the modifier you hold. `/healwall`, or the
"HW" button on the minimap, opens its settings (lock, the click tooltip, scale and the click
bindings), which also live in Esc > Options > AddOns > HealWall. Drag the button to move it
around the minimap, and right-click it to lock or unlock the frame. Drag the thin ring that
shows around the frame while you point at it to move HealWall. Your
clicks are saved per character and work in both talent specs, unless you tick "Use different
clicks for each spec" to give each its own. See [PRD.md](PRD.md) for the requirements and
milestones.

Each big bar, in your own group, shows up to 3 debuffs you can cure, newest on the right,
each labelled with the click that cures it and bordered in its type's color: bright blue
for magic, amber for disease, purple for curse and green for poison. Any debuff you can cure
also lights the bar's edge in the newest one's color, with a thin black line inside so it
shows on every class color. Crowd-control and boss debuffs light a thicker edge that pulses
once. A Priest also sees their own Renew, Weakened Soul and any Prayer of
Mending on the left.

Pets show under their group's players on half-height bars. A big pet bar is named with its
owner, such as "Wolfie (Huntard)", and shows Prayer of Mending and one curable debuff.

A compact bar, for the raid's other groups, shows health, mana, incoming heals, aggro and
range, the name cut to fit, Renew and Prayer of Mending as small green and gold squares,
and the newest debuff you can cure as a small icon with a thinner lit edge, but no cure
label or Loud edge. A
compact pet bar shows the pet's name, Prayer of Mending and one debuff. Every bar, big or
compact, takes the same clicks. If you're moved to another raid group in combat, the big
column switches to it when combat ends.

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
- `spec/` holds the busted tests. `spec/helpers/addon.lua` stubs just enough WoW API to
  load every file in `HealWall.toc`, in order, and returns the addon's namespace. A spec
  can fire events through it, such as `PLAYER_LOGIN`, to smoke-test the real files.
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
