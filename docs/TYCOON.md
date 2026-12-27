# Tycoon

A classic Roblox tycoon, on the engine: a plot each, droppers over belts, buttons
to step on, a building that goes up a piece at a time. It is a pack
(`ServerStorage.Packs.Tycoon`) with one map, **Ice Works**, for six players.

Nobody sees a menu on the way in. You join, the first free plot is yours, and you are
standing on it in third person. **M** (or F1) opens the engine's menu, as anywhere.

## Playing it

**For a look:** `pack_load Tycoon` in the console (an admin), then `gamemode Tycoon`.

**As the place's game:** Dev Tools > Packs > Tycoon > **Autoload**. The place then goes
straight into it. A place that plays a pack of its own has no hub
([HUB.md](HUB.md#what-each-server-is)), so with it ticked the main menu's Multiplayer and
Zombies are off: a tycoon is best as a place of its own. Set the place's player limit
to its plots (six on Ice Works).

| | |
|---|---|
| **Buying** | step on a button. Its name and price are over it, green when you can pay. What it buys goes up at once |
| **Money** | droppers drop blocks on the belts; what they are worth waits at the collector until you step on the gold pad. One thing on sale collects for you from then on |
| **Around the map** | ice crystals pay when they are shot to pieces, and grow back. The gun cases you can buy have guns in them (a gun the place has not got says so) |
| **Dying** | three seconds, then back on your plot, whatever brought you back. **Respawn** in Roblox's own menu (Esc) works here too (`roblox_allowrespawn`) |
| **Everybody's look** | their own R15 avatar, moving with its own animations (`roblox_r15`, `roblox_avataranims`: [R15.md](R15.md)). For Roblox Plus spawn effects as well, set `roblox_spawneffects 1` |
| **Leaving** | the plot is empty again for the next player. Money and everything bought are saved, for each map, and are back on whichever plot you get next time |
| **Every plot taken** | you are in all the same, in the street, and the next to be free is yours |
| **The scoreboard** | money, and what comes in a second |

**The camera:** scroll to zoom out and in, all the way in to your own eyes
([below](#scroll-to-zoom)). **F** goes between first and third person.

**Nobody can hurt anybody**, till the host says so: `sv_tycoon_pvp 1` (or the mod
menu's **Tycoon Menu**), and even then nobody can be hurt on their own plot.

**The mod menu's Tycoon Menu**, and the console, for whoever runs the place:
`tycoon_cash 5000 [player]`, `tycoon_buyall [player]` (both need `sv_cheats`),
`tycoon_reset [player]` and `tycoon_pvp`.

## A map of your own: Dev Tools > Hooks > Tycoon

**New tycoon map** makes one: snow, a street and as many plots as you say, each
with a belt, a collector, two droppers, an upgrader and their buttons. It plays as
it is. Then build one plot up:

1. **Select something in it**, and it is *this plot*. **Dropper**, **Belt**,
   **Upgrader** and the rest go down where you look. A belt runs the way you are
   looking; look at a belt, and a dropper or upgrader goes over the middle of it.
2. **Build anything**: walls, a roof, a second floor, from parts or the Toolbox. It has
   to be inside the plot's Model.
3. **Select it, and press Make a button for what is selected.** It is bought from then
   on. The price it offers is a bit more than the last one's; type your own beside it.
   Several things selected become one. Move the button where you like.
4. **Its buttons** lists them all, with the price and what has to be bought first.
5. **Check the plots** says what is wrong, each with the parts to select: a block that falls
   off a belt, a button for something that is not there, something nobody could ever
   pay for. And **how it goes**: buying the cheapest each time, when each thing is
   bought and what comes in a second after it. That is the place to get prices right.
6. **Copies of it > In place of the others** puts this plot where every other one is,
   turned as they were. **One where you look** adds another.

While the tab is open the plots are outlined, and this one's buttons are named and
the way its blocks go is drawn: green to the collector, red if they never get there.
Everything is one Ctrl+Z.

**A tycoon kit from the Toolbox** will not run by itself: its scripts wait for Roblox
characters, and the engine has its own. Its models are fine: take the scripts out, put
the parts in a plot, and make buttons for them.

### The tags

What the tab puts down, for the Tag tab or your own hands. All of it is inside the
plot's Model.

| Tag | On | Attributes |
|---|---|---|
| `tycoon_plot` | the plot's Model | `Order`: which is given out first |
| `tycoon_button` | a part | `Buys`: the Name of what it buys (several with commas), `Price`, `After`: what has to be bought first, `Label` |
| `tycoon_dropper` | what blocks fall from | `Value` (5), `Every` seconds (2), `BlockSize`, `BlockColor`, `BlockMaterial` |
| `tycoon_conveyor` | a part; blocks go to its front, and so does whoever stands on it (the engine's `Conveyor`, docs/MOVERS.md) | `Speed` (8) |
| `tycoon_upgrader` | a part across a belt | `Times`, `Adds` |
| `tycoon_collector` | the end of the line | |
| `tycoon_pad` | where the owner picks it up; none: paid straight away | |
| `tycoon_auto` | while it is up, money comes by itself | |
| `tycoon_spawn` | where the owner comes in, facing its front | |
| `tycoon_sign` | the owner's name | `Text`: `%s'S ICE WORKS` |
| `tycoon_giver` | with `GlacierUse`: hands the owner a gun | `Weapon` |
| `tycoon_bounty` | anywhere, with `Destructible`: pays whoever breaks it | `Worth` (25) |

A place to stand for when every plot is taken: `spawn_any`, outside them.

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
- **On a controller** the third-person button steps out: close, middle, far, then your
  own eyes. **On a phone**, pinch on the right of the screen, or **VIEW**.
- **Keys:** `bind equal zoomin`, `bind minus zoomout`.

| Cvar | Default | |
|---|---|---|
| `sv_camera_zoom` | 0 | on, for everyone |
| `sv_camera_zoom_max` | 45 | studs, the furthest (Tycoon: 60) |
| `cl_camera_zoom_wheel` | 1 | 0: your wheel goes on changing weapon (Settings: Scroll to zoom) |
| `cl_camera_zoom_speed` | 1 | how far a notch goes |
| `cl_camera_zoom_rush` | 1 | the view opening and closing as it flies |

## For code

- `Gamemodes/Tycoon` runs it, on the server: who stands on what button, what they have, what
  has come down each line. Nothing a client says is believed but that its screen is ready.
- **The blocks are not on the server.** Each dropper says when it began and the way its blocks go;
  every client draws them from the shared clock, and the server counts what has
  arrived from the same sums. So six full plots cost it next to nothing, and no block ever
  jams.
- `Systems/Tycoon/Rules` (plain Lua: money, buttons, the way of a block, saves) and `Read`
  (a plot's tags as Rules wants them) are shared by the game, the screen, Dev Tools and
  `tools/test_tycoon.lua`.
- The map is made by `tools/build_tycoon_map.py`; `tools/check_tycoon_map.py` walks every
  plot as it is bought up, and CI runs both.
- A save is the player's own section, `Tycoon`: for each map, the money and the names of what
  was bought. Rename something players have bought and it is for sale again.
