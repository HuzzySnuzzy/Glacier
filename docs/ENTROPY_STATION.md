# The Entropy Station pack

Abiotic Factor, in space: scavenge, carry, craft, build, eat, sleep, and
keep the station's other residents off you. A content pack (`src/ServerStorage/Packs/Entropy_Station/`)
made of items, one weapon, a test map and one system, built only on the
engine's public hooks, so it is also the worked example of a pack that
brings code ([PACKS.md](PACKS.md), Systems).

**Every model is a placeholder box** named after its item. Replace any of
them with real art of the same name, beside its module, and nothing else
changes: placement, pickups and drops all measure the model's bounding box,
not the box's size. A held model is gripped by its `PrimaryPart` at its
`GripAttachment`, or at the item's `grip` (see PACKS.md). With neither, the
puppet holds it at its first part's centre, and your first-person hands hold
it as the core pack's Knife is held (`holdLike`, `cl_holdlike`): the Pipe
Club along the blade, a ration bar or a kit box in the knife hand.

## Playing it

The pack ships **off**: it changes the hotbar and the controls for everyone,
which a plain server does not want. Turn it on from the console with
`pack_load Entropy_Station` (an admin), then `loadmap Entropy_Outpost` -- a yard
with three rooms of things to search, a workbench, and two floodlights. The
kitchen has a sink, a stove and a toilet; the office has a water cooler, a
research terminal and junk to strip; the storeroom has a cot.

**The main menu** (F1, and the join screen) is titled ENTROPY STATION while
the pack is loaded, with a live "crew online" line under it
(`Systems/Entropy_Station/Menu.luau`). Behind it is the station itself, as
the engine draws every game's menu: blurred, with the camera circling slowly
round you (`cl_menu_blur`, `cl_menu_cinematic`; see the README). For the
join screen, before anyone has spawned, put a part tagged **MenuCamera**
where the shot should be -- the camera circles that instead.

While it is loaded Shift sprints and Alt walks slowly, even for someone who
had them the other way round (`sv_entropy_shiftsprint 0` leaves the keys
alone), and sprinting works crouched too
(`sv_entropy_crouchsprint 0` turns that back off).

| Key | |
|-----|---|
| Hold E (+use) | search a box, pick something up, open a crate or door, switch a lamp, craft at a bench, sleep in a bed, use a toilet, drink at a sink (or fill your empty bottles), strip junk for parts |
| I | the backpack: your bag on the left, the hotbar and what is selected under it, crafting or the open container on the right. I, Escape or E closes it (E on release, so the box you just shut does not reopen) |
| 1-9, 0 | hotbar slots 1 to 10; mouse wheel as well, and Q (Triangle / Y) goes round your guns |
| left click | with food or medicine in hand: use one (it takes a second) |
| left click / R / right click | holding something to build: put it down / turn it / pack up the build you aim at (see **Building**) |
| Shift / Alt | sprint / walk slowly (the other way round: turn off Shift sprints in Settings > Keys, `cl_shiftsprint 0`) |

**The hotbar** has ten slots while this pack is loaded (it sets `mp_slots
10` and `mp_slotrules free` on start; `sv_entropy_hotbar 0` leaves the
engine's four named slots alone). Any item goes in any slot, as a stack --
ten bandages in slot 4 are one slot showing x10 -- and the held one's count
shows bottom right where a gun's ammo would. Food and medicine are used
straight from the hand with left click, one at a time.

**The backpack panel** has your bag, the **Hotbar** (two rows of five, the
held one outlined), and on the right crafting or the open container. Every
slot -- bag, hotbar, container -- works the same way:

| Mouse | |
|-------|---|
| drag | move it there -- into an empty slot, onto the same thing to top that stack up, onto something else to swap them. Works between any two of bag, hotbar and container, both ways. Hold Ctrl while dropping to move just one. |
| click | select it; the details below say what it is and offer its actions |
| shift-click | send the whole stack across: bag to the open container (or to the hotbar when none is open), container to bag, hotbar to the open container (or the bag) |
| ctrl-click | the same, one at a time |
| right-click | everything you can do with it: Use, Analyze, Salvage, To hotbar, Place, Store / Store one, Take / Take one, Split, Drop / Drop all, Put in bag / Put one in bag |

With a container open: **Take all** (R) moves everything that fits into
your bag, and **Store matching** (F) puts every stack from your bag that the
container already holds into it. Both keys only work while the panel is
open -- in play R still reloads, and F is whatever you put on it -- and are set by
`cl_entropy_key_takeall` and `cl_entropy_key_store`. **Sort** (bag or
container) merges stacks and orders them by category, then name. **Put
away held** puts the held slot's stack back in the bag. Escape closes the
menu, then the panel.

**Building** has no mode: what you hold is what you build. Put a buildable
thing in your hands -- pick its hotbar slot, or **Place** in the bag menu,
which puts it in your hands and shuts the panel -- and a see-through copy
follows your aim, resting on the surface and snapped to the item's grid:
green where it fits, red where it does not (too far, or something in the
way). It is carried as a packed kit (`heldModel`), not as the full-size
thing in front of your face.

| Holding a buildable | |
|---|---|
| left click (RT) | put one down. The stack in your hand is topped up from your bag as it runs out, so a pile of walls goes down one after another; after the very last one your hands are left empty |
| R (X) | turn it -- by the item's step; it stays turned for the next one |
| right click (LT) | pack up the build you are aiming at (outlined red; a crate must be empty) |

Pick another slot or put it away and the copy is gone. **With empty hands**,
aiming at something you built shows the same right click to pack it up --
how the last one you put down comes back. A packed-up build goes back into
your hands (onto the same kit's stack, or into the empty hand), ready to put
down somewhere else; only when neither fits does it go to the bag. Walls and
floors snap to 3 studs, so walls meet floor edges.

**Crafting** lists every recipe with what you have of each input. Recipes
marked `[Workbench]` need you within 10 studs of one -- the map's, or one
you built (a workbench is made by hand).

**Discovering recipes.** A recipe shows up once you have picked up one of
its materials -- scrap metal opens what is made from scrap -- as in Abiotic
Factor. Each one it opens comes up as its own **Recipe unlocked** card at
the top right, one after another (quicker when many are waiting), naming
what opened it and where it is made. The crafting list counts the ones
still to find. What you have found is your own and is saved.
`sv_entropy_discovery all` asks for every material instead of one; `off`
shows every recipe from the start.

**Needs.** Four bars bottom left, all of them refilled on respawn:

- **Hunger and thirst** empty over 30 and 20 minutes. At empty you take
  damage until you eat or drink.
- **Energy** runs down over 45 minutes awake. Tired at 15% slows you a
  little; Exhausted at 0 slows you a lot.
- **Bladder** fills on its own over 30 minutes, and faster with everything
  you drink (and a little with what you eat). Use a toilet before it is full.
  If you don't, you have an accident: a puddle, everyone nearby is told, and
  you are Soiled and slower for a minute and a half.

**Interactables that take items** (docs/PROPS.md: `UseRequires`,
`UseConsumes`) count your backpack as well as your hotbar, and take from the
hotbar first, then the bag.

**Breath.** With your head under water (any water: docs/WATER.md) a Breath
bar appears over the needs and empties over 15 seconds. Empty and still
under, you drown: 10 damage a second until you surface. Out of the water it
fills again in 3 seconds, and the bar goes away when it is full.

**Sleeping.** Use a bed, a sleeping bag or the map's cot to lie down. The
screen goes dark and energy comes back: a sleeping bag takes 30 seconds from
empty, a bed half that. You wake when you are rested, when you use the bed
again, or when something hurts you. **The last bed you lay down in is where
you respawn.**

**Water.** A sink or water cooler fills every Empty Bottle you carry, or if
you have none, gives you a drink. A Water Bottle leaves an Empty Bottle when
you drink it.

**Food.** Zeds sometimes drop **Mystery Meat**. Raw it barely fills you and
will probably make you **Sick** for 45 seconds: hungrier and thirstier, you
throw up now and then, and you're slower. Cook it at a **Kitchen Stove**
(Crafting at the stove) into **Cooked Meat**, which is filling and safe.

**Salvage.** Most made things can be taken apart in the bag (**Salvage**)
for some of what went into them. Junk around the facility (old computers,
printers, chairs, shelving, a microwave, a dead generator) can be
**stripped** with E for parts by kind: electronics give plastic, wire and
sometimes a circuit board or battery; furniture gives scrap, cloth and pipe;
appliances give scrap, wire and sometimes a battery or pipe. Stripped junk
comes back after 10 minutes.

**Research.** Advanced parts (Battery, Circuit Board) lock the recipes that
use them. A locked recipe shows `[Research: ...]` in the crafting list until
someone analyzes one of the part at a **Research Bench** (the office has a
research terminal; you can also build one): right-click the part in your bag
and choose **Analyze**. It is used up. Research belongs to the whole server,
so one person analyzing a battery unlocks battery recipes for everyone.

**Skills** (the Skills tab) level up from doing:

| Skill | XP from | Perk per level |
|-------|---------|----------------|
| Crafting | crafting anywhere but a stove | 4% chance a craft gives one material back |
| Reclamation | salvaging items and stripping junk | 8% chance of one more of each part |
| Cooking | cooking at a stove | cooked food fills 5% more; raw food is less likely to make you sick |

Levels go to 10, at 30 x level² XP.

**Your level** is 1 plus every skill level you have (so 1 to 31), shown at
the top of the Skills tab. Everyone else sees it on the **player card** over
your head: a gold `LVL` badge and your display name. Cards are drawn in the
world rather than on top of it, so a wall hides the card just as it hides
the player, and a card never gives away someone sneaking up. They hide when
the player dies, and fade out past `cl_entropy_playercard_range` studs.
`cl_entropy_playercards 0` turns them off. The level rides on the Player as
the `EntropyLevel` attribute, so a mode or a scoreboard can read it too.

**Dying** leaves your bag where you fell, for 10 minutes, for anyone to open.

## What is in it

| Category | Items |
|----------|-------|
| Resources | Scrap Metal, Cloth, Tape, Wire, Battery, Circuit Board, Plastic, Pipe; made: Metal Plate (bench), Rope |
| Food | Ration Bar, Canned Food, Water Bottle, Empty Bottle, Mystery Meat (zeds), Cooked Meat (stove) |
| Medical | Bandage (hand), First Aid Kit (bench) |
| Building | Workbench (hand), Barricade (hand), Sleeping Bag (hand), Metal Wall, Floor Panel, Door, Storage Crate (16 stacks), Work Lamp (with glare, needs Battery research), Ladder (climbable), Bed, Toilet, Research Bench, Kitchen Stove (needs Circuit Board research) |
| Weapon | Pipe Club (bench), Throwing Knife (rogue, thrown; bench), Mending Wand (healer bolts; bench) |
| Gear | Five class sets, head / body / legs (worn: right-click, Wear; all bench): Brawler (melee), Marksman (ranged), Infiltrator (rogue), Field Medic (healer), Technician (engineer); and the Medic Armband (accessory) |
| Engineering | Drone Station, Turret Blueprint, Material Depot (bench; see docs/CLASSES.md) |
| Enemies | Soldier (USP, M4A1 or Glock; in uniform and helmet, skin tones varied), Zed (shown as "Zombie"; in rags, grey-green) |

**On the outpost map** two NPC spawners (docs/NPC.md, Spawners on a map)
fill themselves when you come near, out of sight. The soldier post, out in
the yard past the kitchen, keeps up to two soldiers alive. The dead come back
one at a time, two minutes apart. The zed pit, past the office, keeps up to
four zeds, and the dead come back the next time you return. Both put their
NPCs away once you have been gone a while. Tag a part `NPCSpawner` to add more.

**Soldiers**: `npc_create soldier [count] [roam]` spawns them in front of
you. Each patrols its own patch: 35 studs round where it was spawned, or
`roam` if you give it. Out of a fight it keeps within 90 studs of there; in
one it follows you anywhere, and walks back to its patch once it gives up.
It sees only ahead, about 110 degrees wide, and takes a moment to make out
someone at a distance or at the edge of its view. It hears footsteps only
close: a run at about 12 studs, a walk (the walk key) at about 5, a crouch at
about 3, and standing still not at all. Crouch or walk up behind one and it
will not know you are there. Gunfire it hears from far off.

Soldiers work together. One that spots you, or is shot, calls it to every
soldier within 60 studs, and they come at a run. Get within about 8 studs of
one and it breaks off and sprints for cover, then fights from there. At long
range (past 60 studs) it often crouches to shoot, steadier and lower. On its
rounds it now and then looks its gun over. A dead soldier
drops its gun, and sometimes a ration bar, bandage or water bottle. Their
guns come from the core pack; one this server lacks is skipped.

**Every weapon drops.** In Entropy any weapon can be dropped (G), the pipe
club and other melee included, and a player who dies drops every weapon
they carried around their body, to be picked up again
(`sv_dropWeapons`, `sv_dropMelee`, `sv_dropOnDeath` and `sv_dropAllOnDeath`
are all on while the pack runs).

**Zeds**: `npc_create zed [count]`. The dead, after Call of Duty
zombies: they always know where the closest player is, through any wall, and
come for them by the shortest way round. Each rolls its own pace, so a horde
has walkers and runners. A crowd spreads round you rather than queueing. A
swipe takes 34; they have 150 health, and headshots count four times. A dead
one sometimes leaves cloth, scrap or tape.

**Where you are.** Coming into a named region (docs/REGIONS.md) puts its name
across the top of the screen ("THE OFFICE"), every time the name changes.
`cl_entropy_region_cooldown` (seconds, 0) can hold the same name back for a
while; `cl_entropy_region_titles 0` turns it off. The outpost has The Yard, The Office, The Kitchen and The
Storeroom, each with its own lighting. Their ambience ids are empty until set
in Dev Tools.

**In the water you are on your own.** Neither soldiers nor zeds go in. A
soldier shoots you from the shore while it can see you; dive and it loses
you, and gives up after a while. Zeds wait at the edge.

**Soldiers and zeds fight each other.** A soldier is `human` and a zed is
`zombie` (their `faction`). A soldier shoots any zed it sees, as it would
you, and zeds go for the closest soldier or player, whichever is nearer.
Spawn a few of each and stand back. Any new zombie kind is hunted by soldiers
once it says `faction = "zombie"`.

Both have a player's body and the players' animations, with nothing dressed
on. A kind can swap any animation by asset id (`animations` in its
definition), for example a zombie shamble or a swipe. The AI and the
pathfinding behind both are in [NPC.md](NPC.md); their numbers are under
SOLDIERS AND ZEDS in `Systems/Entropy_Station/Server.luau`.

## Making more

**An item** is a module in the pack's `Items/` with a `survival` block, and
a Model of the same name beside it:

```lua
return {
	name = "Duct Lamp",
	slot = "utility",
	heldModel = "EntropyKit",       -- carried as the pack's kit box, not the lamp itself
	survival = {
		category = "Build",          -- Resource, Food, Medical, Build, Weapon, Other
		stack = 5,
		description = "Shown in the backpack.",
		recipe = { station = "Workbench", inputs = { { "Battery", 1 }, { "Pipe", 1 } }, count = 1 },
		consume = { heal = 0, hunger = 0, thirst = 0 },  -- makes it usable from the bag
		place = { grid = 0.5, rotate = 15,                -- makes it placeable (and holdable)
			station = "Workbench",   -- a crafting station once placed
			door = true,             -- swings open on +use
			storage = 16,            -- a container with this many stacks
			lamp = true },           -- its lights switch on +use
	},
}
```

The recipe lives on the item it makes, so an item with a recipe needs no
other change anywhere. Any item from any pack can sit in a bag; one with no
`survival` block is a stack of one.

**A loot box** on a map is any part or model tagged `EntropyLoot` (Dev
Tools offers it), with attributes `LootTable` (`storage`, `office`,
`kitchen`, `medical`), `UseLabel`, and optionally `EntropySlots` (8) and
`RefillTime` (seconds). It fills when first searched and again once the
refill time has passed. The tables are at the top of `Systems/Entropy_Station/Server.luau`.

**A station** on a map is anything tagged `EntropyCrafting` with a `Station`
attribute (`Workbench`).

**Fixtures on a map** are tagged parts or models (Dev Tools or the Tag
Editor), each with an optional `UseLabel` attribute:

| Tag | |
|-----|---|
| `EntropyWater` | a sink or cooler: drink, fill bottles |
| `EntropyToilet` | a toilet |
| `EntropyBed` | somewhere to sleep; `RestRate` attribute (1 = sleeping bag, 2 = bed) |
| `EntropySalvage` | junk to strip; `SalvageKind` attribute: `electronics`, `furniture`, `appliance` or `junk` |
| `EntropyCrafting` with `Station = "Research"` / `"Stove"` | a research terminal / a kitchen stove |

All six are listed, with their attributes and allowed values, in the pack's
`MapTags.luau`: Glacier Dev Tools' Tag tab offers them with an editor for
each attribute, and its Check tab flags a fixture missing one (a loot box
with no `LootTable`, a station with no `Station`).

**An item's** `survival` block also takes `salvage = { { "Class", n }, ... }`
(what Salvage gives), `research = true` (an advanced part: recipes using it
are locked until analyzed), and `returns = "Class"` (what is left after
using one). A placed item can be `place = { bed = true, restRate = 2 }` or
`place = { toilet = true }`.

## Tuning

| Cvar | Default | |
|------|---------|---|
| `sv_entropy_needs` | 1 | hunger and thirst at all |
| `sv_entropy_hunger_minutes` | 30 | full to empty |
| `sv_entropy_thirst_minutes` | 20 | |
| `sv_entropy_starve_damage` | 2 | every 3 s at empty |
| `sv_entropy_loot_refill` | 300 | seconds before a searched box refills |
| `sv_entropy_fatigue_minutes` | 45 | rested to exhausted, awake |
| `sv_entropy_sleep_seconds` | 30 | exhausted to rested on a sleeping bag (a bed is twice as fast) |
| `sv_entropy_bladder_minutes` | 30 | comfortable to bursting on its own; drinking fills it faster |
| `sv_entropy_research` | 1 | 0 opens every recipe without analyzing anything |
| `sv_entropy_discovery` | any | a recipe shows up once you have picked up `any` one of its materials, `all` of them, or `off`: every recipe from the start |
| `sv_entropy_salvage_refill` | 600 | seconds before stripped junk comes back |
| `sv_entropy_breath_seconds` | 15 | head under water this long and you start drowning; 0 = no breath |
| `sv_entropy_breath_refill` | 3 | seconds from empty to full, out of the water |
| `sv_entropy_drown_damage` | 10 | every second out of breath under water |
| `sv_entropy_hotbar` | 1 | ten free hotbar slots with stacks (sets `mp_slots` / `mp_slotrules`) |
| `sv_entropy_shiftsprint` | 1 | Shift sprints, Alt walks slowly (sets each player's `cl_shiftsprint`) |
| `sv_entropy_crouchsprint` | 1 | sprinting works crouched (sets `mv_crouchSprint`) |
| `sv_entropy_groundstrafe` | 0 | keep ground strafing -- ducking lifting you for a split second (sets `mv_groundStrafe`) |
| `cl_entropy_playercards` | 1 | the name and level card over other players' heads (each player's own setting) |
| `cl_entropy_playercard_range` | 100 | studs past which a card is not drawn |
| `cl_entropy_region_titles` | 1 | a region's name across the screen as you come in (each player's own setting) |
| `cl_entropy_region_cooldown` | 0 | seconds before the same name is announced again (0: every time) |

Commands (cheats): `entropy_give <item> [count]` puts items in your bag;
`entropy_clearbuilds` removes every build and everything on the ground.

## What is kept

Through the engine's saves (docs/SAVES.md), section `Entropy_Station`:

- **Each player**: the hotbar and the bag (a gun's magazine with it), the
  four needs, being soiled or sick (the time left), skills, the gear they
  have on, the things they have picked up (which recipes they know), the
  bed they wake in, and **where they were standing** (and which way they
  faced) on that map. Put back as they first spawn after joining: where they
  left off, if that spot is still on the same map, has ground under it and
  nothing built over it; otherwise in their bed if it still stands, otherwise
  at a spawn. Dying forgets the spot -- a dead player comes back at their bed.
- **The world**: every build on each map (where, whose, a crate's
  contents, a door left open, a lamp left off), the facility's research,
  and what is left in containers someone has searched. Those refill on
  their own clock again from when they are put back.
- **The map's own doors and switches** keep themselves with `SaveState`
  (docs/MOVERS.md): a map door left open stays open.

A world is the HOST'S (`sv_save_world host`, the default: a private
server's owner, else whoever hosts -- docs/SAVES.md): each player who hosts
comes back to their own builds, research and boxes. Builds still belong to
the map they were placed on: another map has its own. The pack turns on
`sv_host_public`, so a public server's first player hosts too; the host is
an admin of their world, and whoever they make admin (`admin <name>`) is
kept in it.

## The station page

**Entropy Station** in the main menu (under Options) opens a page about
this world:

| Section | For | What |
|---|---|---|
| This world | everyone | whose world it is, who hosts, the map, how saving is going (saved how long ago, in memory only, or not here because another server has it open), builds and research so far. **Save now** for admins. |
| You | everyone | **Unstuck**: back to your bed, or a spawn (once a minute). **Start my character over**: your bag, hotbar, gear, skills, discoveries and bed are forgotten and you go back to the join screen (nothing is dropped). |
| Admins | the host | everyone here, the host and admins marked; **Make admin** / **Remove admin**, and the saved admins who are not here. Kept with this world. |
| Wipe | the host | **Wipe the world**: builds, research, what containers hold and the map's doors and switches start over, and the map loads again; everyone keeps their character. **Wipe all** does that and starts everyone here over too. Who the host made admin is kept. |

Anything that cannot be undone takes two clicks. The server checks who is
asking for each (the `manage` action).

**Air**: a region with `World_Oxygen` false (a vented room, outside the
hull) spends your breath as water does, then you suffocate.

## Not here yet

There is no structure health or raiding, and no power network.
