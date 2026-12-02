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

A panel in Studio for building maps, built from `plugin/` in this repo:

```sh
rojo build plugin.project.json --plugin GlacierMapTools.rbxm
```

That writes it straight into Studio's plugins folder; restart Studio (or
reload plugins) after rebuilding. It is under **Plugins > Glacier > Map Tools**.

- **Maps.** *Open* moves a map out of `ReplicatedStorage.Maps` into
  Workspace so you can edit it; *Close* puts it back. *New* starts one with a
  floor and a spawn. Press **Play** with a map open and that map is the one
  that loads. *Export* saves it to a file -- put it in
  `src/ReplicatedStorage/Maps/` so the repo has it (and if the repo also has
  that map as a `.model.json`, delete that one, or both get built).
- **Props.** Everything in `ServerStorage.Props` (`src/ServerStorage/Props/`).
  Click one and a preview follows the mouse, resting on whatever surface is
  under it and snapped to the grid; **R** rotates, **Shift+R** back, click
  places, **Esc** stops. Placed props go in the open map's `Props` folder.
- **Tags.** The engine's tags as toggles on the selection, each saying what
  it does: spawns, clip brushes, ladders, usables. The list is
  `ReplicatedStorage.MapTags` -- a system that reads a new tag adds it there
  and the panel offers it.
- **Spawn arrows.** While the panel is open, every spawn shows which way
  players will face.

Everything it does is a single Ctrl+Z.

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
    Weapons/  Items/          one module per weapon / item
  ServerScriptService/
    Glacier1/                 the engine (a Script; its children run too)
      init.server.luau        boot: remotes, console, admin, client install
      *.server.luau           one server system each
      Registry.luau           how server systems reach each other
      Gamemode/               gamemode modules (see its README)
      Player/                 the client controller, cloned into each
                              player's PlayerGui; its modules are the client
      Console/ menu/ fx/      ScreenGuis, also cloned into PlayerGui
    GunGame.server.luau
```

## Content that lives in Studio

The code expects some things that are not code. Until they are in `src/`,
a Rojo build runs but those features idle (no maps to load, invisible
weapons). Save each from your Studio place with right-click > Save to File
as `.rbxm`, into `src/ReplicatedStorage/`:

- `Vehicles` -- the vehicle library
- `R6Rig` -- the puppet every body wears (without it, a plain default R6
  is built at runtime)
- `viewmodel` -- the first-person arms
- one Model per weapon and item, named exactly like its module
  (`ak47`, `glock`, `Knife`, `HEGrenade`, ...)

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
