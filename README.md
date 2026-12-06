# Glacier

A Source-style FPS engine for Roblox: kinematic movement (CS/Quake air
strafing and surfing), lag-compensated hitscan weapons, an item system,
vehicles, a Source-style console with cvars and binds, and a gamemode layer
on top.

## Building

The repo is a [Rojo](https://rojo.space) project. With
[Rokit](https://github.com/rojo-rbx/rokit) installed:

```sh
rokit install                      # fetches the Rojo version pinned in rokit.toml
rojo build -o Glacier.rbxlx        # builds the place
```

Open `Glacier.rbxlx` in Studio. Build output is gitignored; `src/` is the
only thing to edit.

To work live in an existing place instead, run `rojo serve` and connect from
the Rojo Studio plugin: code syncs in, and anything in the place that is not
in `src/` is left alone.

## Map Tools (Studio plugin)

A level editor in the spirit of Hammer, inside Studio, built from `plugin/`:

```sh
rojo build plugin.project.json --plugin GlacierMapTools.rbxm
```

That writes it straight into Studio's plugins folder; restart Studio (or
reload plugins) after rebuilding. **Plugins > Glacier > Map Tools.**

**Tools** -- one at a time; while one is on it has the mouse.

| Tool   | Does |
|--------|------|
| Select | Click to select, Shift+click to add, Alt+click takes the whole group. Handles in three modes: **Move** in grid steps, **Resize** a face onto the grid (one part), **Rotate** by the grid angle. Alt+arrows / Alt+PgUp/PgDn nudge, relative to the view. |
| Block  | Drag on any surface -- or empty space, for the ground at y = 0 -- to draw a brush rising *Height* off it: a slab for a foundation, a thin tall one for a wall. Block, wedge or cylinder; wedges come tagged `slope` so they collide as their true slope. A grid is drawn under the cursor. |
| Paint  | Click a part to give it the palette's material and colour; Alt+click picks them up. |
| Prop   | Place things from `ServerStorage.Props` (`src/ServerStorage/Props/`), resting on the surface under the cursor; R / Shift+R turn them. |

**Grid**: `[` and `]` go finer and coarser (0.125 to 64 studs), with a snap
switch and a 15/45/90 degree angle. Remembered between sessions.

**On the selection**: nudge, duplicate (in place, then nudge it off),
delete, rotate, *Snap* back onto the grid, and **Make hollow** -- a block
becomes a room of six walls the grid size thick. Draw the building's
footprint, hollow it, cut the doors.

**Palette**: the material and colour new brushes are drawn with and Paint
applies.

**Maps**: *Open* moves a map out of `ReplicatedStorage.Maps` into Workspace
to edit; *Close* puts it back; *New* starts one with a floor and a spawn.
New brushes go in the open map's `Geometry` folder, props in `Props`. Press
**Play** with a map open and that map is the one that loads. *Export* saves
it to a file -- put it in `src/ReplicatedStorage/Maps/` so the repo has it
(and if the repo also has that map as a `.model.json`, delete that one, or
both get built).

**Tags**: the engine's tags as toggles on the selection, each saying what it
does -- spawns, clip brushes, ladders, usables, light glare and lens flare -- from
`ReplicatedStorage.MapTags`. Spawn arrows show which way each spawn faces.

Every change is one Ctrl+Z.

## Layout

How the pieces talk to each other -- boot order, the client frame, the
network surface, where to add things -- is in
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

The folders under `src/` ARE the place. Each maps onto the service it is
named after, and file names decide the instance class:

| File                          | Becomes                                    |
|-------------------------------|--------------------------------------------|
| `Foo.luau`                    | ModuleScript `Foo`                         |
| `Foo.server.luau`             | Script `Foo`                               |
| `Foo.client.luau`             | LocalScript `Foo`                          |
| `Foo/init.server.luau`        | Script `Foo`, with the folder's files as its children |
| `Foo/init.meta.json`          | sets the class/properties of folder `Foo` (ScreenGuis, Frames) |
| `Foo.rbxm` / `Foo.rbxmx`      | whatever you saved from Studio, as-is      |

```
src/
  ReplicatedStorage/          shared by server and client
    Glacier.luau              the engine's front door: require this one
    Config.luau               every cvar and console command
    Maps/                     the dev map; your maps while you build them
  ServerScriptService/
    Glacier1/                 the engine (a Script; its children run too)
      init.server.luau        boot: remotes, console, admin, client install
      *.server.luau           one server system each
      PackServer.server.luau  installs content packs at boot
      PackList.luau           packs to install from Roblox, by asset ID
      Registry.luau           how server systems reach each other
      Gamemode/               gamemodes: Custom (the default) and GunGame
      Player/                 the client controller, cloned into each
                              player's PlayerGui; its modules are the client
      Console/ menu/ fx/      ScreenGuis, also cloned into PlayerGui
  ServerStorage/
    Packs/Entropy_Station/    Abiotic Factor in space: scavenging, crafting,
                              building, needs (docs/ENTROPY_STATION.md);
                              ships off -- `pack_load Entropy_Station`
docs/examples/Base/           the old starter pack, to copy weapons and items from
                              (not built; the core content is the Glacier1 Base
                              Pack in PackList)
    Props/                    what Map Tools places
```

## Content packs

Weapons, items, maps and models come in packs: one Model holding each
module with its world model inside it. A pack in `src/ServerStorage/Packs/`
is installed at boot; a pack saved to Roblox is installed by listing its
asset ID in `Glacier1/PackList.luau`, or live with `pack_load <id>`.
`pack_list` shows what is installed. Format, publishing and the ownership
rule are in [docs/PACKS.md](docs/PACKS.md).

## NPCs

Server-run characters that see ahead and hear close (so you can sneak up on
them), roam a patch, path round anything, and fight with real weapons or bare
hands. A pack defines a kind (`Glacier.DefineNPC`) and
`npc_create <kind> [count]` spawns them; the Entropy Station pack ships soldiers and
zeds. See [docs/NPC.md](docs/NPC.md).

## Controllers

Gamepads work out of the box: sticks, a console-style default layout,
rumble, menu navigation, and aim assist for controller players only. Layout,
settings and how the aim assist behaves are in
[docs/CONTROLLER.md](docs/CONTROLLER.md).

## Content that lives in Studio

The code expects some things that are not code. Until they are in `src/`,
a Rojo build runs but those features idle (no maps to load, invisible
weapons). Save each from your Studio place with right-click > Save to File
as `.rbxm`, into `src/ReplicatedStorage/`:

- `R6Rig` -- the puppet every body wears (without it, a plain default R6
  is built at runtime)
- `viewmodel` -- the first-person arms: Torso, Left Arm, Right Arm (with a
  `RightGripAttachment`) and a Humanoid; the player's Shirt, Pants and Body
  Colors are put on it at runtime (without it, default arms are cut from the
  R6 rig)

(Or ship any of them in a pack's `Assets`.) Weapons, items, maps and
vehicles go in packs -- see [docs/PACKS.md](docs/PACKS.md).

Maps go in `src/ReplicatedStorage/Maps/`, one `.rbxm` per map, named as
`loadmap` should find it. `Dev_Baseplate` is built in (it is a
`.model.json` in that folder) and is what the server loads at boot until
`mp_startmap` says otherwise: a floor, four `spawn_any` spawns, and stairs, a
ramp, a surf ramp, boxes and a wall to test movement against.

Gamemode modules other than the ones in this repo go in
`src/ServerScriptService/Glacier1/Gamemode/` as `.luau` files.

`python tools/check_place.py` builds the place and lists exactly what is
still missing.

## Checks

```sh
python tools/check_place.py
```

Builds with Rojo, then checks the BUILT place against the code: every
`require(script.Parent.X)`, every `script:WaitForChild("X")` and every shared
module must exist as the right class, and no script may be the wrong kind for
where it sits (a client controller saved as a Script runs on the server).
CI runs it on every push.

## Place settings

`default.project.json` sets the ones the engine depends on:

- `Workspace.StreamingEnabled = false` -- movement and vehicles are simulated
  on the client against the map geometry. With streaming on, geometry outside
  the streaming radius is not on the client, and players fall through it.
