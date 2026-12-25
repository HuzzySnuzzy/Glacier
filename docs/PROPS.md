# Props: things that break, and things that do something

Two tags turn a Part or Model on a map into something players interact with,
and either can carry its **own code**: a ModuleScript named `Behavior`
inside it, which the engine runs at the moments that matter.

| Tag | What it is |
|-----|------------|
| `Destructible` | Has a health pool. Bullets and grenade blasts take it down; at 0 it breaks -- glass shatters, the rest crumbles -- and can come back after a while. |
| `GlacierUse` (Usable) | Shows a `+use` prompt (`[Hold E] Open Locker`). Holding the key (`cl_use_hold`, or the thing's own `UseHold` seconds; `UseRepeat` seconds uses it again while held) runs the thing's `OnUse`. With `UseHoldTell` the server also hears when someone starts and stops holding on it: `Glacier.On("UseHolding", function(player, instance, holding) end)`. |

**Examples to try and copy:** Dev_Baseplate (the map the server boots
into) has a `PropsDemo` group west of the spawns -- a glass window (one
shot), a plank wall (a Model: its planks break together), brick and
concrete walls, an explosive barrel whose Behavior sets off a large
explosion (`Glacier.Explode`: whoever is near is hurt, and the props in
reach go off too), a moon and a sun (`TimeTargets`) whose
Behaviors ease the lighting to night or day when shot (ahead of the spawns,
`WeatherPanel`: buttons that set the weather and the temperature, shot or used,
and never break), a bullet whiz test
(`WhizTest`: stand on the pad, +use the button, and the box down range fires
12 harmless rounds just past your head through `Glacier.WeaponServer.ShootFrom`;
Closer / Farther move the box from 20 to 1100 studs away -- past 420 it
stands on the `FarRange` strip beyond the baseplate -- and Gunfire plays
each round's shot from the box -- the test's `Distance` and `Gunfire`
attributes. Up to 420 it fires an AK-47 burst; from 700 the `Railgun` (a
stand-in sniper round if no pack has one), single shots 2.5 s apart, as
being sniped at. The box aims for each round's drop and drag, so it passes
your head at any range), and a light switch, a swinging door, a med
station (UseCooldown), a repair console that mends everything broken, an
armory button that drops one of every weapon on the floor in front of it, a
trade-in that takes a Glock for an AK-47 (`UseConsumes`), and a jammed gate
that only opens with a knife in hand (`UseRequires`, `UseRequiresHeld`).
Each Behavior module is short and commented.

**In Studio** (Glacier Dev Tools, Tag tab): select the part or model, tick
the tag, set its attributes, and press **Add script (Behavior)**. That puts a
`Behavior` module inside it from a template with the hooks that fit how it
is tagged, and opens it. Press Play.

## Destructible

| Attribute | Default | |
|-----------|---------|---|
| `MaxHealth` | 100 | damage it takes to break. A rifle shot is about 30; 1 breaks on any hit |
| `BreakEffect` | `auto` | `shatter` (thin shards), `crumble` (chunks), `vanish` (just gone), `none` (nothing shown: the script does it). `auto`: glass or see-through shatters, the rest crumbles |
| `RespawnTime` | 0 | seconds until it is whole again; 0 stays broken until the map reloads, or is cleaned (`Glacier.CleanMap`) |
| `BreakSound` | glass / crumble | a sound id for the break |

The engine keeps `Health` (what is left) and `Broken` on it while the map
runs. On a **Model**, the whole model is one prop: hitting any part of it
counts, and every part breaks together -- a wall of planks, a window with its
frame.

Breaking hides it -- every part goes see-through and stops colliding (and
blocking shots), its lights, decals and GUIs go off -- and the clients throw
shards of it out from where it was hit (`Player/PropFX`). The shards are only
a sight: they sit in `BulletFX`, which movement ignores, so nobody trips on
glass. `cl_prop_debris` sets how many (0 none, 2 twice as many).

What damages it: player and NPC bullets that meet it -- stopped by it, through
it or glancing off it (docs/BULLETS.md) -- grenade blasts
within reach (by distance to its surface), and `Glacier.DamageProp`.

## Usable

`GlacierUse` already shows a prompt; these attributes shape it:

| Attribute | |
|-----------|---|
| `UseVerb` | the prompt's verb (`Use` when left out) |
| `UseLabel` | what the prompt calls it (its name when left out) |
| `UseLabelFrom` | an attribute of the player's: what the prompt calls it to them, while they have it (a price that is each player's own) |
| `UseCooldown` | seconds before anyone can use it again |
| `UseEnabled` | `false` hides the prompt and refuses the use -- a script can switch it (a locked door, a spent terminal) |
| `UseTeam` | a team's name: only its players see the prompt and can use it |
| `UseWith` | an attribute's name: only players who have it set to `true` (`mp_bomb`, the one carrying the bomb) |
| `UseOnlyFor` | a player's UserId: only they see the prompt and can use it (`UseNotFor`: everyone but them) |
| `UseRequires` | items needed, and kept: `Keycard`, `Battery x2, Tape` |
| `UseConsumes` | items needed, and used up by the use: `Fuse`, `Scrap Metal x3` |
| `UseRequiresHeld` | `true`: one of those items must be in hand, not only carried |
| `UseDeniedText` | what the player is told when short (`Needs Keycard` when left out) |

A Usable that is also Destructible cannot be used once broken.

### Needing items, using them up

An item list is names separated by commas, each with an optional count:
`Keycard`, `Battery x2, Tape`, `2 Wire; 3x Pipe`. Names are item classes or
their display names, in any case, spelled exactly. A near miss is not taken
for some other item.

The items are counted wherever the player keeps them: the engine's hotbar
slots, and every source a pack adds. Entropy Station adds its backpack, so
a keycard in the bag opens the door as well as one in hand. With
`UseRequiresHeld`, one of them has to be the thing in hand.

- **The prompt says what it takes**, in amber: `Press E to open Door  (needs Keycard)`,
  `(uses Battery x2)`.
- **Short of something**: nothing happens. No cooldown starts, nothing is
  taken, `OnUse` does not run, and the prompt says why in red for a moment
  (`Needs Keycard`, `Needs Battery x2`, `Hold the Keycard`, or your
  `UseDeniedText`).
- **Has it all**: what `UseConsumes` lists is taken (the item in hand first,
  then the rest of the hotbar, then the bag), and the use goes ahead.
- **A name that is no item** (a typo) can never be had, so the thing is
  never usable, and the server says so in the output once.
- A thing that takes items runs its **client** `OnUse` only once the server
  has said yes. One that takes nothing runs it at once, as before.

A script can still change any of these while the game runs. The jammed gate
below takes its own `UseRequires` off once it has been pried open.

## The Behavior module

```lua
-- Behavior, a ModuleScript inside the tagged Part or Model
return {
	server = {
		Init      = function(ctx) end,   -- once, when its map loads
		OnUse     = function(ctx) end,   -- +use pressed on it (Usable)
		OnDamaged = function(ctx) end,   -- hit (Destructible)
		OnBreak   = function(ctx) end,   -- health reached 0
		OnRepair  = function(ctx) end,   -- whole again
	},
	client = {
		OnUse     = function(ctx) end,   -- on the presser's own screen
	},
}
```

Every hook is optional. The **server** table is the one that may change the
world; **client** `OnUse` runs only on the screen of whoever pressed it -- for
a UI, a sound, a camera move. The module sits in the map, so it is required
on both sides: keep anything server-only inside the server functions, never
at its top level. A hook that errors is reported in the output with the
prop's full name, and goes no further.

`ctx` in every server hook:

| | |
|---|---|
| `ctx.instance` | this Part or Model |
| `ctx.Glacier` | the engine facade: players, health, inventory, NPCs, signals |
| `ctx.player` | the player who did it (nil for an NPC or a script) |
| `ctx.attacker` | who did it: a Player, or an NPC's model |
| `ctx.Damage(n)` `ctx.Break()` `ctx.Repair()` `ctx.Health()` `ctx.SetHealth(n)` | act on this prop |

And per hook:

- **OnDamaged**: `ctx.amount`, `ctx.health` (before the hit), `ctx.kind`
  (`"bullet"`, `"explosion"`, `"script"`), `ctx.point`, `ctx.direction`.
  Return a number to change the damage, `0` to ignore the hit.
- **OnBreak**: `ctx.point`, `ctx.direction`, `ctx.kind`. Return `false` to
  skip the built-in break (hiding it and throwing shards) and do your own.

Examples:

```lua
-- A vending machine: a can every 5 seconds (UseCooldown 5).
return { server = {
	OnUse = function(ctx)
		ctx.Glacier.GiveWeapon(ctx.player, "Soda")
	end,
} }
```

```lua
-- An armory: one of every weapon (guns, blades, grenades), on the floor.
return { server = {
	OnUse = function(ctx)
		local at = ctx.instance.Position
		for i, class in ipairs(ctx.Glacier.WeaponNames("weapons")) do
			ctx.Glacier.DropItem(class, at + Vector3.new(3, 1.5, (i - 1) * 2.5))
		end
	end,
} }
```

```lua
-- A fuel tank: only blasts hurt it, and it goes off when it breaks.
return { server = {
	OnDamaged = function(ctx)
		if ctx.kind ~= "explosion" then return 0 end
	end,
	OnBreak = function(ctx)
		local boom = Instance.new("Explosion")
		boom.Position = ctx.instance:GetPivot().Position
		boom.Parent = workspace
	end,
} }
```

```lua
-- A door that opens once.
return { server = {
	OnUse = function(ctx)
		ctx.instance:PivotTo(ctx.instance:GetPivot() * CFrame.Angles(0, math.rad(90), 0))
		ctx.instance:SetAttribute("UseEnabled", false)
	end,
} }
```

## From code

```lua
Glacier.DamageProp(part, 50, { attacker = plr, kind = "script" })
Glacier.BreakProp(part)
Glacier.RepairProp(part)
local health, max = Glacier.PropHealth(part)
Glacier.On("PropBroken", function(instance, attacker) end)
Glacier.DropItem("AK47", position, { velocity = Vector3.new(0, 10, 0) })  -- a pickup on the floor
Glacier.WeaponNames("weapons")   -- every gun, blade and grenade, sorted
Glacier.On("Used", function(player, instance) end)   -- after any items were taken

-- What a player carries, anywhere: the hotbar and every pack's source.
Glacier.CountItem(player, "Battery")
Glacier.TakeItem(player, "Battery", 2)         -- returns how many it took
Glacier.AddItemSource("My bag", {              -- a pack's own inventory
	Count = function(player, class) return 0 end,
	Take = function(player, class, n) return 0 end,
})
```

## Settings and commands

| Cvar | Default | |
|------|---------|---|
| `sv_destructibles` | 1 | 0: nothing breaks |
| `sv_prop_damage_scale` | 1 | every hit on a prop, times this |
| `cl_prop_debris` | 1 | how many shards a break throws |

`prop_break` (cheat) breaks the Destructible you are looking at;
`prop_repair` mends every broken one on the map.

Dev Tools' **Check** tab flags a `Behavior` that is a Script rather than a
ModuleScript, one that returns nothing, and one sitting in something neither
tag runs it for.
