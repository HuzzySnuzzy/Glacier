# Tycoon

An ice works. Mine ice off the glacier, race it home before it melts, sell what your
machines make of it, and build your plot up until drones do the mining and nothing melts
any more. Then give it all up for a buff that is yours for good, and do it again faster,
further out. It is a pack (`ServerStorage.Packs.Tycoon`) with one map, **Ice Works**, for six
players, and nothing in it is a fight.

Nobody sees a menu on the way in. You join, the first free plot is yours, and you are
standing on it in third person with a pick in hand. **M** (or F1) opens the menu: the
pack's own ([below](#the-screen)).

## Playing it

**For a look:** `pack_load Tycoon` in the console (an admin), then `gamemode Tycoon`.

**As the place's game:** Dev Tools > Packs > Tycoon > **Autoload**. The place then goes
straight into it. A place that plays a pack of its own has no hub
([HUB.md](HUB.md#what-each-server-is)), so with it ticked the main menu's Multiplayer and
Zombies are off: a tycoon is best as a place of its own. Set the place's player limit
to its plots (six on Ice Works).

| | |
|---|---|
| **Mining** | swing at an outcrop. Every so many blows a piece comes off, into your arms or onto your sled. What is mined grows back |
| **Hauling** | it melts from the moment it is off, and is worth less the smaller it gets. The screen says what you carry, what it is worth now and when the next piece is gone. In the cave it lasts twice as long, by the volcano it goes half as fast again |
| **Selling** | walk up to the hopper and it tips itself: each piece goes down the belt, through the machines you have, and is paid for at the end |
| **Buying** | step on a button. Its name and price are over it, green when you can pay. What it buys goes up at once |
| **Drones** | fly out for ice by themselves, one kind to a dock, break it off the same ice you mine and bring it home, and keep at it while you are out ([Drones](#drones)). **Bores** bring theirs up from under the plot |
| **What to do next** | the panel at the top left: a goal, what it pays, how far along it is and what is in the way of it, with a marker on the place it is about. After the goals, orders for ice, for ever ([Goals](#goals-and-orders)) |
| **A blizzard** | every six minutes, for 75 seconds: it snows hard, everything melts half as fast, and cosmic ice is out in the rings of stones |
| **A motherlode** | every two and a half minutes, for a minute: one place on the map gives two pieces for one, under a pillar of light |
| **Dying** | three seconds, then back on your plot, whatever brought you back; what you carried is gone. **Respawn** in Roblox's own menu (Esc) works here too (`roblox_allowrespawn`) |
| **Everybody's look** | their own R15 avatar, moving with its own animations (`roblox_r15`, `roblox_avataranims`: [R15.md](R15.md)). For Roblox Plus spawn effects as well, set `roblox_spawneffects 1` |
| **Blood** | none (`sv_blood 0`), whoever falls off what |
| **Leaving** | the plot is empty again for the next player. Money and everything bought are saved, for each map, and are back on whichever plot you get next time |
| **Every plot taken** | you are in all the same, on the street, and the next to be free is yours |
| **The scoreboard** | money, and what comes in a second |

| Ice | Where | A piece, raw | Lasts | Takes |
|---|---|---|---|---|
| Glacier ice | outside your gate | $6 | 45 s | any pick |
| Lake ice | the frozen lake | $14 | 50 s | any pick |
| Deep frost | the cave | $30 | 70 s | the steel pick |
| Amber ice | the old forest | $80 | 65 s | the steel pick |
| Volcanic permafrost | the crater | $240 | 60 s | the reinforced pick |
| Gold-veined ice | the gold mine | $700 | 75 s | the reinforced pick |
| Cosmic ice | a blizzard, or the crash site | $2,400 | 60 s | the reinforced pick |
| Aurora crystal | the aurora ridge | $6,500 | 80 s | the crystal pick |
| Black ice | the abyss | $40K | 60 s | the aurora pick |
| Tide glass | the sunken harbour | $250K | 80 s | the obsidian pick |
| Ancient ice | the buried temple | $1.8M | 90 s | the obsidian pick |
| Thunder ice | storm peak | $16M | 55 s | the Tidebreaker |
| Absolute zero | absolute zero | $200M | 120 s | the Thunderhead |

**What you see at the ice.** The ice a swing would hit is outlined: ice blue, red where
your pick will not do, amber where you have no room left. Over it: what it is and what a
piece fetches, a bar for the piece you are on, a pip for every piece left, and what to do or
what is wrong (HOLD MB1, COME CLOSER, NEEDS A STEEL PICK, NO ROOM: RUN IT HOME, MINED OUT).
Every blow of yours puts its number on the ice, `+1` as a piece comes off, or TOO HARD. The
numbers are 20 a blow times the pick's `Power`; a piece takes 20 for each of its blows
(`Ice.BLOW`). `Systems/Tycoon/MineHud.luau` draws it.

A better pick also hits harder, and with enough behind it brings down several pieces at a blow.
In your arms you carry 3; the **wooden sled** takes 6, the **steel** one 10 and melts them
slower, the **insulated** one 16 and melts nothing; then the **motor sled** (24), the **hover
sled** (36) and the **cargo sled** (48), each faster than the last.

These numbers are the top of `Systems/Tycoon/Ice.luau`; what a sled, a pick or a machine
does is on it, in the map.

## The plot

Sixty-one things to buy, from the wooden sled at $30 to the Thunderhead. The hall you begin in
is the first of six rooms, and behind it they open one after another, each with a line of its own
over its own belts:

| Room | What is in it |
|---|---|
| The hall | crusher, melter, sculptor, the picks, every sled, the first drones |
| The upper floor | docks for the drones that fly further, and the **museum** your relics stand in |
| **Cold Store** | a lake ice bore, block saw, polisher, the thermos, an ice vault (all you sell x1.5) |
| **Foundry** | bores for permafrost and gold, the smelter, press and mint, dynamite, golden scales (all x2) |
| **Laboratory** | bores for aurora and black ice, centrifuge, laser, gem cutter, a telescope (all x2) |
| **Reactor** | bores for ancient and thunder ice, tesla coil, cold chamber, condenser, the singularity (all x3) |

**Two things to hold**, in the slots after your pick: the **thermos** (what you carry does not melt
for 25 seconds; again after 90) and **dynamite** (lay it at a lump of ice and stand back; again
after 60).

## Growing

**The workshop** (X, or up on the d-pad) sells levels: KEEN EDGE (a harder blow), BIGGER STRAPS (room),
BETTER PRICES, WOOL WRAP (melts slower), SPIKED BOOTS (speed), OILED GEARS (what comes in by itself), LONG
ARMS (loose ice comes to you from further off). Each level is dearer than the last; at levels 10, 25,
50, 75 and 100 of the edge and the prices, all of it doubles. One at a time, ten, or as many as you
can pay for.

**Rebirth.** For $30M the first time, and more every time, you give up the plot, the workshop and the
money, and choose **one buff, for good**. Take the same one again and it stacks:

| Buff | Each time |
|---|---|
| GOLDEN TOUCH | x1.4 on everything you sell |
| MIGHTY SWING | x1.6 on every blow |
| OVERCLOCK | x1.5 on what drones and bores bring in |
| BIG BACK | +5 room (6 times) |
| STILL FROZEN | x1.6 on ice you bring in at least 90% whole |
| SHATTER | +15% that a blow brings twice as much down (6 times) |
| BARGAIN | 12% off every button and level (7 times) |
| HEAD START | begin with money: $2K, then ten times as much (8 times) |
| TAILWIND | 6% faster on your feet (5 times) |
| NIGHT SHIFT | +25% of what comes in while you are away, and 2 hours more of it (3 times) |

Every rebirth is worth 25% on all you sell besides, and **opens somewhere**: the crash site after
one, the abyss after two, the harbour after three, the temple after four, storm peak after five,
absolute zero after seven. What you have found stays: relics, outposts, places.

**Out in the world**

- **Relics**, twelve of them, lie where nobody looks. Each is 5% on everything, for good, and stands
  in your museum.
- **Outposts**: a board at every place. Build it, and your ice sells right there for 80% of its price,
  and you can **travel** to it from the menu (Z on your own plot, or X).
- **The collection** (in the same menu) has every ice, relic, place and outpost, with a word on where
  what you lack might be.

**While you are away** your lines go on at a quarter of what they make, for two hours at most, and it is
handed to you as you come back.

**How long it takes:** played by somebody who never stands still, a first life is about twenty-two
minutes and each of the next nine ten to fifteen, by `tools/tycoon_pace.lua`. People take half as long
again, or twice as long.

## Goals and orders

Fifty-five goals, one after another, from breaking your first ice to a tenth life. Each says what to do,
how, and what it pays; the marker stands over the place, or the button, or the next thing in the way of
it (no money yet, a pick too weak, arms full). One that a map has nothing for is passed over, so a map
of your own needs none of it. `Systems/Tycoon/Goals.luau` has them, one a line.

**Orders** come beside them from the first life on: so many of a kind of ice for somebody, for a good deal
more than it is worth. When the goals are done the orders go on.

**Buttons:** the d-pad, or the keyboard.

| D-pad | Key | |
|---|---|---|
| Up | X | the workshop, rebirth, travel and the collection. Lit when a rebirth is to be had |
| Left | Z | home, to your plot; on your plot, where you can travel to. Not with ice in hand, and not twice in a row |
| Down | B | put down what you carry |
| Right | N | the store |

**F** goes between first and third person, and the wheel zooms ([below](#scroll-to-zoom)).

**For whoever runs the place**, in the console and the mod menu's **Tycoon Menu**:
`tycoon_cash 5000 [player]`, `tycoon_buyall [player]`, `tycoon_rebirths 3 [player]`,
`tycoon_explore [player]` (every place, relic and outpost), `tycoon_blizzard [seconds]`,
`tycoon_lode` (these need `sv_cheats`) and `tycoon_reset [player]`.

## Drones

A `tycoon_dropper` with a `Drone` attribute (a kind of ice) is a dock. A piece is let go
of over it every `Every` seconds, and drones fly out for them:

- **How many:** as many as it takes without any of them hurrying: two for the ice at the
  gate, up to nine for a cave at the other end of the map. They take turns, and the first
  sets off as it is built, so the first piece comes when the first one is back.
- **The way:** up out of the dock, round whatever is built, in under a roof by its door,
  and down over the ice. It is looked for once, a little at a time, and again when
  somebody builds something across it. Give them room: about 7 studs clear all round, so a
  doorway wants to be 8 high. A dock that is shut in on every side is said in the output, and
  its drones then fly straight through what is there.
- **The ice:** the three nearest places of that kind they can get to. A piece really goes
  off one each time, on everybody's screen, and grows back within
  five seconds (`Ice.DRONE.back`), each by itself. They leave the last two pieces of a place for whoever has a pick,
  as long as there is more to be had at another.
- **The money** goes by the clock, as any dropper's does.

How fast they fly, how long they dig, how many there can be and how many pieces they
leave are in `Ice.DRONE` (`Systems/Tycoon/Ice.luau`); their sound is `ty_drone`.

## The store

Passes and products, for Robux, through Roblox's own window: double cash, ice that melts
half as fast, a stronger arm, fifteen minutes of your drones' work at once, a blizzard
now. What each says is what it does, every time: nothing is left to chance.

**Nothing is on sale until you make it.** On the Creator Hub, under your game's Monetization, make
a Pass or a Developer Product for each one you want, and put its id in
`Packs/Tycoon/Shop.luau`. One with `id = 0` is seen by you alone (a developer), marked so.
Try one without paying: `shop_give double`, and `shop_give double off`.
Your own things go in the same list ([PACKS.md](PACKS.md#the-shop)), and what they do in
`Gamemodes/Tycoon/Sales`.

## The screen

The main menu is the pack's: its name, WORKSHOP, REBIRTH, TRAVEL, COLLECTION, STORE and GO HOME
instead of classes, barracks and guns, and a card with what you have built. So is the instrument in the corner: it counts what
you haul instead of rounds, each piece in its slot in the colour of its ice. FRIENDS,
OPTIONS and QUIT are as they were.

**Its pictures** are `assets/tycoon/dial.png` (the instrument) and `menu.png` (the planks,
the card's frame, the name in ice, the icons), uploaded; their ids are `DIAL.sheet` and
`MENU.sheet` in `Systems/Tycoon/Look.luau`. `tools/art/tycoon.py` draws them: drawn anew,
upload them again (Studio: View > Asset Manager > Bulk Import) and change the ids. With an
id at 0 it is the engine's own menu or instrument, in the pack's colours. A few of its icons (the
book on the d-pad, the lock on a gate) are on the engine's own sheet, `assets/hud/kit.png`
([README](../README.md)): until that one is uploaded, others stand in.

## A map of your own: Dev Tools > Hooks > Tycoon

**New tycoon map** makes one: snow, as many plots as you say, each with a hopper, a belt
and a collector and the first six things to buy, and ice to mine around them. It plays as it is.
Then build one plot up:

1. **Select something in it**, and it is *this plot*. The hopper, belts, machines, drones,
   sleds and picks go down where you look. A belt runs the way you are looking; look at a
   belt, and a machine or a dropper goes over the middle of it.
2. **Build anything**: walls, a roof, a second floor, from parts or the Toolbox. It has
   to be inside the plot's Model.
3. **Select it, and press Make a button for what is selected.** It is bought from then
   on. The price it offers is a bit more than the last one's; type your own beside it.
   Several things selected become one. Move the button where you like.
4. **Its buttons** lists them all, with the price and what has to be bought first.
5. **Ice and places** puts ice out on the map, of any of the thirteen kinds, places
   where it melts slower or faster, and gates, outposts and relics. A model of your own is ice too with the `tycoon_ice` tag: its parts called
   `Shard` go one after the other as it is mined.
6. **Check the plots** says what is wrong, each with the parts to select: a hopper over no
   belt, a block that falls off one, a drone with no ice of its kind, two relics with one number,
   a gate to a place there is not, a button for something that is not there, something nobody could ever pay for. And **how it goes**: buying the cheapest each
   time, when each thing is bought and what comes in a second after it, mining by hand
   all along. That is the place to get prices right.
7. **Copies of it > In place of the others** puts this plot where every other one is,
   turned as they were. **One where you look** adds another.

While the tab is open the plots are outlined, and this one's buttons are named and
the way its blocks go is drawn: green to the collector, red if they never get there.
Everything is one Ctrl+Z.

**A tycoon kit from the Toolbox** will not run by itself: its scripts wait for Roblox
characters, and the engine has its own. Its models are fine: take the scripts out, put
the parts in a plot, and make buttons for them.

### The tags

What the tab puts down, for the Tag tab or your own hands.

**In a plot's Model:**

| Tag | On | Attributes |
|---|---|---|
| `tycoon_plot` | the plot's Model | `Order`: which is given out first |
| `tycoon_button` | a part | `Buys`: the Name of what it buys (several with commas), `Price`, `After`: what has to be bought first, `Label` |
| `tycoon_hopper` | where mined ice goes in, over the start of a belt | `Reach` (7 studs) |
| `tycoon_conveyor` | a part; what is on it goes to its front, and so does whoever stands on it (the engine's `Conveyor`, [MOVERS.md](MOVERS.md)) | `Speed` (8) |
| `tycoon_upgrader` | a machine across a belt | `Times`, `Adds`; `Makes`: `Block`, `Cubes`, `Water`, `Sculpture`, `Crate`, `Ingot`, `Coin`, `Gem`, `Vial`, `Cell` or `Core`, what comes out of it |
| `tycoon_collector` | the end of the line | |
| `tycoon_dropper` | what drops blocks by itself | `Value` (5), `Every` seconds (2), `BlockSize`, `BlockColor`, `BlockMaterial`; `Drone`: the kind of ice its drones bring it, worth what that is ([Drones](#drones)); `Ore`: the kind it bores for itself |
| `tycoon_perk` | something its owner is better for: a sled, a pick | `Pick`, `Power`, `Carry`, `Sled` (`Wood`, `Steel`, `Insulated`, `Motor`, `Hover`, `Cargo`), `Melt`, `Speed`, `Feed`: the best of each counts. `Sells`: all they sell is worth so many times as much, every one of them. `Item`: `Thermos` or `Dynamite`, to hold |
| `tycoon_stand` | a relic as it stands on a plot: seen once its owner has found it | `Number` |
| `tycoon_spawn` | where the owner comes in, facing its front | |
| `tycoon_sign` | the owner's name | `Text`: `%s'S ICE WORKS` |
| `tycoon_pad` | for a tycoon where money waits: the owner picks it up here. None: paid straight away | |
| `tycoon_auto` | with a pad: while it is up, money comes by itself | |

**Out on the map:**

| Tag | On | Attributes |
|---|---|---|
| `tycoon_ice` | a Model to mine, its pieces called `Shard` | `Tier`: `common`, `blue`, `uncommon`, `amber`, `rare`, `gold`, `mythic`, `aurora`, `black`, `tide`, `ancient`, `storm` or `zero`; `Chunks` (6), `Regrow` seconds (10), `Blizzard`: only there during one (mythic is so anyway) |
| `tycoon_zone` | a part round a place | `Melt`: 0.5 half as fast, 1.5 half as fast again; `Label`; `Area`: the place it is, in a word, to be found; `Rebirths`: how many it takes to mine there |
| `tycoon_gate` | a part across the way in: shut for whoever has not been reborn so often | `Rebirths` (1), `Label`, `Area` |
| `tycoon_post` | a Model, with a part `Pad` to step on and one `Flag` | `Area`, `Label`, `Price` |
| `tycoon_relic` | anything, to be found | `Number`: one each, saves go by it; `Label` |

A place to stand for when every plot is taken: `spawn_any`, outside them.

**Without the mining** it is a classic dropper tycoon still: leave the hopper and the ice
out, and put droppers over the belt.

## Scroll to zoom

The camera's zoom is the engine's, for **any mode** that turns it on:
`sv_camera_zoom 1` (a mode's `Glacier.Set("sv_camera_zoom", true)` while it runs).
Tycoon does; Multiplayer and Zombies leave it off, so the wheel changes weapon there as it did.

- **The wheel** goes out and in, further a notch the further out you are, and quicker the
  quicker you spin it. It glides rather than steps, the view opens a little as it
  flies out, and close in it is over your shoulder; further out it comes behind you
  and rises, for a look at the whole plot. A wall in the way brings it in, as in third
  person always.
- **All the way in** is first person, gun in hand. One notch out is third.
- **Aiming a gun** (sights or scope) is from your eye, then back out to where you were.
- **Weapons** are on their number keys and Q while the wheel zooms. A wheel bound to
  something else (jump, say) stays bound to that.
- **On a controller** press the right stick in (R3): out to 20 studs, in to 10, into your
  eyes, as Roblox's own camera does. It takes the quick melee's place while the zoom is on. The third-person button steps out: close, middle, far, then your
  own eyes. **On a phone**, pinch on the right of the screen, or **VIEW**.
- **Keys:** `bind equal zoomin`, `bind minus zoomout`.

### Round your avatar

Scrolled out, the camera is loose, as Roblox's own is: hold the **right mouse button** to
turn it about you. The cursor is on the screen otherwise. You walk by where the camera looks
and turn the way you walk; stand still and you keep facing where you were.

- **What you do goes to the cursor.** A gun shoots at what is under it, and you turn to it as
  you fire. A pick or a knife goes to what is under it if that is near (16 studs), else
  straight ahead of you. **E** takes what is in front of you, or what the cursor is on.
- **Ctrl** locks the camera behind your shoulder, and lets it go again, like Roblox's shift
  lock: the mouse looks, and you face where it does. It stays as you left it when you scroll in
  and out. In your own eyes there is nothing to lock, and Ctrl dives as it does everywhere;
  scrolled out, hold C while sprinting to dive.
- **The right mouse button** turns the view here, so aiming down sights is for when the
  camera is locked or you are in your own eyes.
- **A controller and a phone** turn the camera about you with the stick or a finger. There is no
  button for the lock until you give it one: `bind <button> camlock`, or Settings > Keys, *Lock the
  camera (zoomed out)*.
- `sv_camera_zoom_free 0` (a mode's) or `cl_camera_free 0` (yours) keeps it behind you always.
- A pack that aims something itself asks `Glacier.Look()`: the way what you do goes, whatever
  the camera is doing.

| Cvar | Default | |
|---|---|---|
| `sv_camera_zoom` | 0 | on, for everyone |
| `sv_camera_zoom_max` | 45 | studs, the furthest (Tycoon: 60) |
| `sv_camera_zoom_free` | 1 | scrolled out it goes round you; 0: always behind you |
| `cl_camera_free` | 1 | the same, yours (Settings: Free camera zoomed out) |
| `cl_camera_zoom_wheel` | 1 | 0: your wheel goes on changing weapon (Settings: Scroll to zoom) |
| `cl_camera_zoom_stick` | 1 | 0: R3 goes on being the quick melee (Settings: Right stick press zooms) |
| `cl_camera_zoom_speed` | 1 | how far a notch goes |
| `cl_camera_zoom_rush` | 1 | the view opening and closing as it flies |

## For code

- `Gamemodes/Tycoon` runs it, on the server: who stands on what button, what they have, what
  has come down each line. Its `Mine` is the ice (blows, loads, the hopper, home), its
  `Drones` where the drones go and what they break off, its `Progress` goals, levels, rebirths, relics,
  outposts and motherlodes, its `Sales` what the store sold. Nothing a client says is believed but that its screen is ready
  and what it pressed: the server works out whether they may, and what it costs.
- **Nothing that moves is on the server.** Each dropper says when it began and the way its
  blocks go, a load says what was in it as of when and how fast it melts; every client draws
  them from the shared clock, and the server works out what has arrived, and what is left
  of it, from the same sums. So six full plots cost it next to nothing.
- `tools/build_picks.py` makes the eight picks' models. The handle is the first part and runs
  along Z, the head at +Z, the point at -X: that is away from you as you hold it. A model of
  your own the same way round needs nothing else, as long as its handle is called `Handle` (in
  `IcePick.luau`, `holdAt` is where your own hand closes on it, `bodyGrip` how a body holds it).
- `Systems/Tycoon/Ice` (kinds of ice, picks, sleds, melting, blizzards), `Rules` (money,
  buttons, the way of a block, saves), `Growth` (levels, buffs, relics, away), `Goals` and `Read` (a
  map's tags as they want them) are shared by the game, the screen, Dev Tools and the tests. All of
  them are plain Lua: `tools/test_ice.lua`, `tools/test_tycoon.lua`, `tools/test_growth.lua`;
  `tools/tycoon_pace.lua` plays ten lives through and says how long each took.
- On screen: `Client` (what is on it), `LoadHud` (the load), `Haul` (ice in your arms, on
  sleds, drones), `Blocks` (the belts), `GoalHud` (the goal and its marker), `Pages` (workshop, rebirth, travel, collection), `World`
  (gates, relics, outposts, the motherlode as you have them), `Look` (colours and pictures).
- The map is made by `tools/build_tycoon_map.py`; `tools/check_tycoon_map.py` walks every
  plot as it is bought up, and every way to the ice, and CI runs both.
- A save is the player's own section, `Tycoon`: for each map, the money and the names of what
  was bought, and what they have grown to there. Rename something players have bought and it is for
  sale again.
