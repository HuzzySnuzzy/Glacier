# Weapon levels: XP, levels and unlocks

Guns earn **XP** from kills and go up **levels**. Levels **unlock**
attachments and camos for that gun (docs/ATTACHMENTS.md).

**It is kept for the whole game, not per pack.** What a player earns goes in
their own save (SaveServer, the engine's `weaponXP` section). It is the same
in every pack, mode and map: a level earned in Zombies is there in
deathmatch. The rules (the curve, the XP a kill gives, what unlocks when)
are one module for the whole game: `ReplicatedStorage.GlacierModules.WeaponLevels`.

## Earning it

- **A kill with a gun** gives it `kill` XP (100), plus `headshot` (50) when
  it was to the head, times `sv_weapon_xp_scale`. Zombies sets that to 0.5:
  a game has many kills.
- **It counts for the gun it was made from.** An AK with a red dot, or
  upgraded at the machine, levels the AK.
- A knife, a grenade, a fall or a trap gives none (no gun did it). A body
  with a `NoXP` attribute gives none.
- XP earned before the save has loaded (a slow DataStore) is added to it
  once it has.

## Levels

Level 1 to 2 takes `first` XP (1000), and each level after takes `step`
more (250): 1000, 1250, 1500 ... up to `maxLevel` (20).

**On screen:**
- Under the ammo count is the held gun's level (`LV 4`) and a bar to the
  next.
- The XP just earned shows over the ammo count. It adds up while kills keep
  coming.
- A **LEVEL UP** banner names the gun, its new level and what it unlocked.
- The gunsmith (N) shows the gun's level and XP in its title. Anything not
  unlocked is dimmed, says "Unlocks at level N", and can't be picked.

## Unlocks

```lua
-- ReplicatedStorage.GlacierModules.WeaponLevels
return {
    maxLevel = 20, first = 1000, step = 250,
    kill = 100, headshot = 50,
    unlisted = "open",        -- not on any list: "open" (from level 1) or "locked"
    unlocks = {
        ["*"] = {             -- every gun
            [2] = { "RedDot" },
            [5] = { "camo:Arctic" },  -- camos as camo:Name
        },
        AK47 = {              -- this gun's own, over every gun's
            [3] = { "RedDot" },       -- the AK gets the red dot sooner
        },
    },
}
```

A gun's own list goes over the every-gun list for the names it has. It
gets every other unlock from the every-gun list. With
`sv_weapon_unlocks 0` everything is open (levels still count). A game mode
that hands out guns with attachments (`Glacier.SetAttachments`,
`Glacier.GunWith`) is not held to them.

The engine ships with an every-gun ladder for its own attachments and camos:
Red Dot 2, Foregrip 3, Fast Mag 4, Woodland and Arctic 5, Laser 6, Heavy
Stock and Digital 7, Extended Mag 8, Weapon Light and Tiger 9, Hex Grid 10,
Carbon Fibre 11, 4x Scope 12, Tide 13, Glacier Charm and Damascus 14, Code
Rain 15, Prism 16, Magma 17, Galaxy 18, Gold 20. A camo with a `price` is on
no ladder: credits buy it, for every gun at once ([CAREER.md](CAREER.md)). A pack's own attachments are open from level 1 until a
list names them (with `unlisted = "open"`).

## Dev Tools

**Gunsmith tab, Levels:**
- **The curve:** top level, the first level's XP, how much more each level
  takes, XP a kill and for the head. It shows what the top level takes in
  all, in kills.
- **Not on any list:** open or locked.
- **Unlocks for:** every gun, or one gun (marked * when it has its own
  list). Its ladder shows each level's unlocks; click one to take it off.
  A gun's ladder also shows, dimmed, what it gets from every gun's.
- **Add to the ladder:** a level, then click any attachment or camo
  installed.
- **Save** writes `ReplicatedStorage.GlacierModules.WeaponLevels` (one Ctrl+Z), and makes
  it if the place has none.

## Settings and console

| | |
|---|---|
| `sv_weapon_xp` | guns earn XP (1) |
| `sv_weapon_xp_scale` | XP a kill gives, times this (1; Zombies 0.5; needs `sv_cheats` to change on a live server) |
| `sv_custom_pay` | the share of it a custom game or a private server pays (0.5; docs/CAREER.md) |
| `sv_weapon_unlocks` | attachments and camos wait for the gun's level (1) |
| `weapon_xp [gun]` | the held gun's (or a named gun's) level, XP and next unlock |
| `weapon_xp_give <amount> [gun]` | XP for it (sv_cheats) |
| `weapon_xp_reset [gun \| all]` | back to level 1 (sv_cheats) |

## For game modes (server)

| | |
|---|---|
| `Glacier.GunXP(plr, gun)` | xp, level |
| `Glacier.GiveGunXP(plr, gun, amount, why)` | XP of your own (a round survived); total, level |
| `Glacier.SetGunXP(plr, gun, xp)` | outright (0 starts it again) |
| `Glacier.GunUnlocked(plr, gun, kind, name)` | ok, the level it needs; kind `"attachment"` or `"camo"` |
| `Glacier.On("WeaponLevelUp", fn(plr, gun, level))` | a gun reached a level |
| `Glacier.WeaponXP` | the rules, both sides: `Level(xp)`, `Need(level)`, `UnlockLevel(gun, kind, name)`, `UnlocksAt(gun, level)`, `NextUnlock(gun, level)` |
