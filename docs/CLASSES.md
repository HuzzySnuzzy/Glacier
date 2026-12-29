# Classes, projectiles, drones and turrets

Glacier's classes work the way Terraria's do: **what you hold and wear
decides your class**. Nobody picks one. A weapon fights as a class, and gear
you wear makes that class stronger.

| Class | What it fights with | What its gear adds |
|---|---|---|
| `melee` | swords, clubs, knives (melee slot, or `range` under 20) | `damage`, `speed` |
| `ranged` | guns (anything with a `fireRate`) | `damage`, `speed` |
| `rogue` | thrown weapons | `stealth`, `stealthRegen`, `stealthStrike` |
| `healer` | heal-or-harm bolts | `heal` |
| `engineer` | drones and turrets | `drones`, `turrets`, `buildSpeed` |

Every class also takes `damage` and `speed`, and a bonus under `all` counts
for every class.

## A weapon's class

A weapon says `class = "rogue"` (or any of the five). If it doesn't, the
class is worked out from its shape:

1. a `projectile` with `heal` is **healer**;
2. `slot = "melee"`, or a `range` under 20, is **melee**;
3. anything with a `fireRate` is **ranged**.

`Glacier.ClassOf(stats)` gives the answer.

## Bonuses

Bonuses come from **sources**. A source is one piece of gear, one perk or
one buff, and each gives `{ [class] = { [key] = n } }`. Sources add up.

```lua
Glacier.SetClassBonus(plr, "hood", { rogue = { damage = 0.1, stealth = 100 } })
Glacier.SetClassBonus(plr, "hood", nil)   -- taken off
Glacier.ClassBonus(plr, "rogue", "damage") --> 0.1 (with `all`)
```

- **`damage`:** a share. 0.1 is +10% damage with that class's weapons.
- **`speed`:** a share. 0.1 is +10% fire rate, or swing rate for melee.
- **Where they live:** as `Class_<class>_<key>` attributes on the Player, so
  both sides read the same numbers.
- **Console:** `class_status` lists yours and where each comes from.
  `class_bonus <class> <key> <value>` (a cheat) sets one by hand.

## Gear and armour sets

Gear is an item with a `gear` block. It's **worn**, not held: head, body,
legs or accessory, one piece each.

```lua
gear = {
	slot = "head",
	set = "Infiltrator",   -- optional: the armour set it is in
	bonuses = { rogue = { damage = 0.1, stealth = 100 } },
	look = { shirt = { 123 }, pants = { 456 }, accessories = { 789, 1011 } },  -- optional
},
```

- **Putting it on:** a pack decides how gear goes on (Entropy Station:
  **Wear** in the bag), then calls `Glacier.Wear(plr, slot, class)`, or with
  `nil` to take it off. The engine (GearServer) does the rest.
- **Each piece's bonuses:** they count while it's on.
- **Armour sets:** a set's own bonus counts **only with every piece on**.
  Two of three gives the two pieces' own bonuses and nothing more.
  - **Where sets live:** a pack's `ArmorSets` module lists them. A piece can
    also name its set itself (`gear.set`); a set's pieces are both.

    ```lua
    return {
        Infiltrator = {
            name = "Infiltrator",
            pieces = { "RogueHood", "InfiltratorJacket", "InfiltratorBoots" },
            bonuses = { rogue = { stealthRegen = 1, stealthStrike = 0.5 } },
            description = "Stealth fills twice as fast; stealth strikes hit 50% harder.",
        },
    }
    ```
  - **Slots:** give each piece of a set a different slot. Two pieces that
    share one can't both be on, so the set could never be full; Dev Tools
    warns about this.
- **How it looks:** `look` puts clothing and accessories on the body over
  the player's own avatar, and takes them off with the piece. It uses
  catalog ids, the same shape as an NPC kind's look. The first-person arms
  wear the new shirt too. `avi_gear_looks 0` turns looks off.
- **On both sides:** `Worn_<slot>` = class, and `ArmorSet_<id>` = true for
  each full set, are attributes on the Player.
- **Console:** `gear_status` lists what you have on and how far through each
  set you are. `gear_wear <item>` and `gear_strip` (cheats) put gear on and
  take it all off.
- **From a script:** `Glacier.WornOf(plr)`, `Glacier.FullSets(plr)`, and on
  both sides `Glacier.AllArmorSets()` / `Glacier.SetProgress(worn)`.

**In Dev Tools' Items tab:**
- **New armour:** makes a piece. Pick its slot, bonuses and set, and paste
  shirt, pants, t-shirt and accessory catalog ids or their links. Its model
  is one box for you to design.
- **Armour sets:** edits the pack's `ArmorSets` module.

## Projectiles

A weapon with `projectile = { ... }` throws or fires something that flies
instead of a hitscan round.

```lua
projectile = {
	speed = 110,     -- studs/s it flies at (120)
	gravity = 0.35,  -- share of sv_gravity (0.5; 0 flies straight)
	-- A ROCKET MOTOR (ReplicatedStorage.GlacierModules.ProjectileMotor), all optional:
	-- launchSpeed = 30,  -- studs/s it leaves the tube at; below `speed`, it
	--                    -- coasts, then its motor lights and drives it up
	-- ignite = 0.12,     -- seconds it coasts first (0.15)
	-- thrust = 600,      -- studs/s it gains each second once lit (to speed in 0.35 s)
	-- exhaust = false,   -- no flame and smoke trail when it lights
	radius = 0.2,    -- how fat it is, for hitting (0.25)
	life = 2.5,      -- seconds before it is gone (3)
	pierce = 0,      -- bodies it goes through before it stops (0)
	heal = 14,       -- a heal-or-harm bolt (below)
	model = "self",  -- look: a copy of the weapon's own model, spinning end over end;
	                 -- or a model's name (a pack's Assets), nose first
	spin = false,    -- a "self" model flies without tumbling (true: a named one tumbles)
	color = Color3.fromRGB(110, 235, 130),  -- look: a glowing ball
	explode = {      -- it goes off where it stops (Explosions, below); true: a grenade's
		grade = "large",   -- "small" / "medium" / "large": the look and the sound
		radius = 26, damage = 140,
		selfDamage = 0.5,  -- share of it you take from your own
		armorRatio = 1,    -- share that gets past body armour (the size's: 0.6 / 0.75 / 1)
		onExpire = true,   -- also when its life runs out in the air (false: only on a hit)
	},
},
```

**In Dev Tools:** Weapons > a weapon > Bullet, shells, flash & scope >
**It shoots**: Bullets, Hitscan or **Projectile** -- picking one switches
to it, and back. A projectile shows only its own settings: its speed,
gravity, radius, life and pierce, and under **EXPLOSION ON IMPACT**:
Explodes (no / where it lands), its size (small / medium / large), radius,
damage, selfDamage, falloff, armorRatio, and whether it goes off in the air when its
life runs out.

**A grenade launcher or a rocket** is a projectile weapon with `explode`:
it hurts what it hits (the weapon's `damage`), then goes off there -- a
grenade launcher's round with `gravity` and a `medium` blast, a rocket
with a `large` one. An RPG-7's rocket is kicked out slowly and then its
motor lights: give it `launchSpeed = 30`, `ignite = 0.12` and a little
`gravity` (0.15) -- it dips as it coasts, then the flame and smoke start
and it drives away at `speed`. The server's rocket and the one on your
screen fly the same curve.

- **The server flies it:** it decides what it hits, whether that's a player
  where they are now, an NPC, a dummy or a wall. Breakable props take its
  damage.
- **Your own appears at once:** your screen draws it leaving your muzzle the
  moment you fire. Everyone else's appears when the server says so.
- **Which way round:** a model flies nose first along its longest side, or
  the side its `ForwardAxis` attribute names; set it by eye in Dev Tools'
  Bullets tab.
- **Turrets too:** `WeaponServer.ShootFrom` launches a projectile for a
  projectile weapon, so a turret can fire one.

## Healer: heal-or-harm bolts

A projectile with `heal` **mends an ally** it touches, by `heal` × (1 + the
healer's `heal` bonus), and **hurts anyone else** at the weapon's damage.
A heal shows a green hitmarker.

**Allies:**
- with `mp_coop` on, every player is an ally (Entropy Station turns it on);
- with it off, allies are players on the same real team (not "FFA");
- NPCs are nobody's ally.

## Rogue: stealth

Rogue gear with `stealth` gives a **meter** that holds that much.

- **Filling:** it fills while you hold back, 25 a second standing still and
  10 moving, faster with `stealthRegen`. It waits 0.6 s after an attack.
- **Emptying:** any attack empties it.
- **Stealth strike:** a rogue attack with the meter full is a stealth
  strike. It does 1.5× damage plus `stealthStrike`, and a thrown weapon goes
  through everyone in its way.
- **On screen:** the meter is a violet bar under the crosshair, bright when
  full.

## Engineer: drones and turrets

Five tagged things make it work. Tag them in Studio (Dev Tools' Tag tab) or
build them in a pack.

| Tag | What it is | Attributes |
|---|---|---|
| `DroneRoute` | a point on the drones' road | `Links` ("Name, Name"), `LinkRange`, `NoAutoLink` |
| `DroneDepot` | the base's store of materials | `Materials`, `DepotAccepts` |
| `DroneStation` | where drones live | `Owner` (UserId), `Drones` (map stations) |
| `TurretSite` | where a turret goes | `Owner`, `Cost`, `BuildTime`, `Weapon`, `TurretModel`, `TurretBuilt` |

### The road

- **Joining up:** route points within `sv_drone_linkrange` (40) that can see
  each other join up. `Links` joins named points at any distance, and
  `NoAutoLink` leaves a point joined only by its `Links`.
- **Flying it:** a drone flies straight when nothing is in the way.
  Otherwise it goes to the nearest point it can see, along the road by A*,
  and off at the point nearest where it's going.

### The depot

- **Depositing:** players press E on a depot to put materials in. Every
  item whose module says `material = n` is worth n.
- **Choosing what it takes:** `DepotAccepts = "ScrapMetal=1, Wire=2"`
  lists what one depot takes instead.
- **Topping up:** `depot_give 20` (a cheat) adds 20 to every depot.

### The job

A drone with nothing to do repeats this:

1. finds the nearest empty site its station serves, which a depot can pay
   for;
2. flies to that depot and takes the cost (`sv_turret_cost`, 5, or the
   site's `Cost`);
3. flies to the site and builds the turret (`sv_turret_buildtime`, 6 s,
   faster with `buildSpeed`);
4. flies home.

### Stations and sites

- **Map stations:** a station with no `Owner` belongs to the map. It has
  `Drones` drones (1) and serves the map's sites, the ones with no `Owner`.
- **An engineer's station:** it has as many drones as their gear's
  `drones`, and serves the map's sites and their own.
- **Placing:** each engineer may place `sv_drone_stations` (1) stations.
- **Turret cap:** each engineer may have `sv_turret_cap` (2) turrets, plus
  their gear's `turrets`. Sites count towards it.
- **Who counts as an engineer:** anyone whose gear gives `drones` or
  `turrets`.

### Turrets

- **Shooting:** turrets shoot hostile NPCs in range and in sight, never
  players, with the owner's engineer `damage` bonus.
- **Weapon:** `Weapon` names a weapon module to fire, so a projectile weapon
  works too. Without one they fire a light built-in gun.
- **After a save:** `TurretBuilt = true` on a site says a turret stands
  there. Saves keep it, and a map can start with one built.

### Your own models

The plain drone, station and turret are **one box each**, for you to
design. Models at the ReplicatedStorage root (a pack's Assets can carry
them) replace them:
- **`DroneModel`:** the drone.
- **`DroneStationModel`:** the station.
- **`TurretModel`:** the turret. Give it a Model named `Head` to turn, with
  an Attachment named `Muzzle` in it; without a Head the whole box turns. A
  site's own `TurretModel` attribute names a different one.

Entropy Station's new items (the gear, the Throwing Knife, the Mending
Wand, the Drone Station, Turret Blueprint and Material Depot) are one box
each too, beside their modules.

### From a script

```lua
local ok, why = Glacier.EngineerCan(plr, "station")   -- or "site"
Glacier.PlaceDroneStation(plr, cframe)       --> station, or nil and why
Glacier.MarkTurretSite(plr, position)        --> site, or nil and why
Glacier.RemoveTurretSite(site)
Glacier.ClearTurretSite(site)                -- the turret down, the site left empty
Glacier.TurretSiteNear(plr, position, 6)
Glacier.EngineerAdopt(model, "site", plr.UserId)  -- a model your pack built
Glacier.DepotStock(depot)   Glacier.DepotAdd(depot, 10)
```

`drone_status` in the console lists the road, depots, stations and turrets.

## In Entropy Station

- **Gear:** wear it from the bag (right-click, **Wear**). Take it off on the
  Skills tab, which lists what you have on, your class bonuses, and each set
  you have a piece of: how many pieces are on, what is missing, and its bonus
  (green once it's active). It's kept in your save.
- **One set per class**, head / body / legs, all made at the Workbench. The
  set bonus needs all three on:

  | Set | Pieces | Set bonus (all three on) |
  |---|---|---|
  | Brawler (melee) | Brawler Helmet, Brawler Vest, Brawler Greaves | +15% damage, swings 15% faster |
  | Marksman (ranged) | Marksman Goggles, Marksman Coat, Marksman Trousers | +15% damage, fires 10% faster |
  | Infiltrator (rogue) | Rogue Hood, Infiltrator Jacket, Infiltrator Boots | stealth fills twice as fast, stealth strikes +50% |
  | Field Medic (healer) | Medic Cap, Medic Scrubs, Medic Trousers | bolts mend 50% more, fire 15% faster |
  | Technician (engineer) | Technician Hardhat, Technician Overalls, Engineer Toolbelt | +1 drone, +1 turret, builds 50% faster |

  Each piece has a small bonus of its own too. The Medic Armband
  (accessory) is in no set, so it can go with any of them.
- **Placeholder look:** every piece's model is one box. No piece has a
  `look` yet; add clothing ids with Dev Tools, or by hand in `gear.look`.
- **Weapons:** the **Throwing Knife** (rogue, thrown) and the **Mending
  Wand** (healer bolts).
- **Builds:** **Drone Station**, **Turret Blueprint** (a turret site) and
  **Material Depot** are placed like any build and saved with the world. A
  depot's materials and the turrets standing on blueprints are saved too.
- **Materials:** Scrap Metal 1, Wire 1, Pipe 2, Circuit 2, Metal Plate 3.
- **Co-op:** `mp_coop` is on, so every player is an ally.

## The dev map

**EngineerDemo** is south-west of the spawns, around x −160, z −175. It has:
- a depot with 30 materials;
- a map station with 2 drones;
- a wall the drones go round by route points;
- three turret sites, the middle one already built.

The map's drones build the two empty sites within seconds of the map
loading, then wait at home with nothing left to do. A row of buttons in
front of the signs (+use) runs it again, and the board above them lists the
steps:

| Button | What it does |
|---|---|
| **Reset** | takes the turrets down (the demo's sites and any you marked here) and fills the depot back to 30: the drones fly to the depot, round the wall and build all three again |
| **+10 Materials** | adds 10 to the depot, for when it runs dry |
| **Send Zeds** | sends 3 zeds at the turrets from past the turret line (the zed comes with Entropy Station) |
| **Be An Engineer** | on and off: +2 drones and +2 turrets as a class bonus (`Glacier.SetClassBonus`, source `dev_engineer`), as gear would give |
| **Place My Station** | your station on the blue pad, with your 2 drones (moved there if you have one) |
| **Mark My Sites** | the two blue pads past the wall become your turret sites; your drones build them from the depot |

Each button says what happened in the console, and `drone_status` there
lists the road, depots, stations and turrets. `Glacier.ClearTurretSite(site)`
(what Reset uses) takes a turret down and leaves its site empty.
