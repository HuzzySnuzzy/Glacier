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

## Dev Tools (Studio plugin)

An assistant for making a Glacier game in Studio, built from `plugin/`.
Studio's own tools do the building; this does the Glacier-specific parts
that are easy to get wrong by hand.

```sh
rojo build plugin.project.json --plugin GlacierDevTools.rbxm
```

That writes it straight into Studio's plugins folder; restart Studio (or
reload plugins) after rebuilding. **Plugins > Glacier > Dev Tools.** (It
replaces Map Tools: delete `GlacierMapTools.rbxm` from the plugins folder if
you had it.)

Each tab's sections start folded -- click a bar to open it; one you opened
stays open -- except the tab's main list or picker. Each section has its
own colour, always the same (from its name): its bar, a stripe down its
contents and its sub-headings, so it is known at a glance. What an action did
("Wrote sounds.Fire", "Playing ... (1.2 s)", an error in red) pops up at
the top of the 3D view and fades, rather than in the panel.

| Tab | Does |
|-----|------|
| **Tag** | The selection's tags: every tag the engine reads (`ReplicatedStorage.GlacierModules.MapTags`) and every tag a pack reads (its own `MapTags` module), grouped by who reads them, with a search box. A tag on the selection shows what it does and an editor for the attributes it reads -- a loot box's `LootTable`, a station's `Station` -- typed, with the allowed values as buttons; an attribute that names other tagged things (a zombie spawn's `Window`) offers their names as buttons to pick. Adding a tag fills in its defaults. **Labels** puts a label over every tagged thing in the world ("Loot box  office"). **Centre mark** (on the panel on the 3D view): a cross and dot at the exact middle of the view, with faint lines right across it -- the line of fire, for lining up a gun's sights in an aim animation with the camera on **Eyes**. **Debug** (also on a small panel on the 3D view itself, with each kind switchable) draws what the engine will do with the map: each mover's path and a ghost where it ends up, a door's unlock side (green) and locked side (red), call buttons' links to what they call, trigger boxes and what they do, ladders' climb faces, water, what is saved as what (two things under one save id in red), links (a line from each thing to what its attribute names, e.g. zombie spawns to their windows, dimmer to the nearest; a name that matches nothing in red), prop brushes, player-only clips and NPC clips -- with the labels. **CREATE** makes a trigger, a door, a lift, a call button, or locks a door from the camera's side. |
| **Packs** | Packs in `ServerStorage.Packs` (what Play installs). **New pack** makes one with its folders, a `PackInfo` and an empty `MapTags`. A pack can hold several games ([docs/PACKS.md](docs/PACKS.md#several-games-in-one-pack)): each is listed as `Pack / Game` with its own Autoload, and **Game** in NEW IN makes another. In a pack: new **Item**, **Weapon**, **System** or **Map** from a template, opened for editing (items and weapons get a placeholder box for a world model; an item in a pack that uses Entropy Station's `survival` block gets one too). **World models** lists modules with none and makes the selection one; **Grip it here** sets the part (or Attachment) a held model is held by. **Autoload** says whether Play installs it. **Export** saves the pack to a file. **Load a pack** inserts one from Roblox by asset id (or from PackList) to edit with every tab: it stays off until you tick Autoload, then plays instead of the original. See [docs/PACKS.md](docs/PACKS.md). |
| **Props** | Every pack's `Assets/Props`, browsed like shelves: its folders (`Props/Warehouse`) are buttons to go into, hovering a prop shows it big in a preview in the bottom right of the 3D view (there while the tab is open), turning slowly as the camera orbits it -- drag across it to turn it yourself -- clicking one picks it -- then click the world to put it down (it's then selected and placing stops, for Studio's own tools; **After a click: keep placing** puts one down every click), each standing on what the mouse is over by the middle of its base (wherever its pivot is), anchored unless switched off, each mesh in it given an invisible box to be walked on (a `PlayerClip` part rounds go straight through; a prop's own `PlayerClip`/`Collision`/`Hull` parts are used instead; **Add collision boxes to selected meshes** does the same to meshes already in the map; the debug view shows them as *Prop brushes*; **Edit collision of** a picked prop opens a copy far above the map to draw its brushes by hand -- **Add box**, **Add slope** (a wedge tagged `slope`), **Box selected meshes**, **A box per mesh**, **Hide mesh** -- moved and scaled with Studio's tools, then **Save** puts them in the library prop and every copy already in a map), on a grid (none, 0.5, 1, 2, 4 studs), **R**/**T** turning it by 90, 45 or 15 degrees. They go into a folder selected in the workspace, else the open map (its `Props` folder if it has one); each one is one Ctrl+Z, tagged `PropAsset` with where it came from. The library itself stays in the pack at Play. |
| **Maps** | Every map -- `ReplicatedStorage.Maps` and every pack's `Maps`. *Open* moves one into Workspace to edit; press **Play** and the open map is the one that loads; *Close* puts it back where it came from (a pack's map back in its pack); *Export* saves it to a file. A map is a Folder, so clicking a part selects the part, not the whole map: **New** makes Folders, and *Open* turns a map that is still a Model into one (Ctrl+Z undoes it; a map already open as a Model has a **Make it a folder** button). The open map's **Picture** (its `MapImage` id, with a preview) is what its loading screen and menus show. |
| **Regions** | Boxes of any size -- two corners, clicked in the viewport or put round the selection, no part size limit -- each with a display name ("The Office"), priority, and its own Lighting, Atmosphere, Sky and Ambience settings (**Capture current** copies the place's look in). **Region looks in the view** (on by default) shows them in Studio as the camera moves through the open map, as in play; the place's own lighting comes back when it's off or the map closes. The map's default region and the engine's (`ReplicatedStorage.GlacierContent.DefaultRegion`, ambience ids empty until set here). Every region is drawn as a box with its name while the panel is open. See [docs/REGIONS.md](docs/REGIONS.md). |
| **NPCs** | The dresser: every kind of NPC (from the code that defines it, its settings, the spawners that name it). Drop one down to change how it looks (shirt, pants, face, hair, hats and skin by id, or a user's whole avatar; several of each for variety; **Preview** stands one in the viewport; **Take look** copies a dressed character) and how it behaves: whom it fights (players, factions, `all`), health, armour, weapons, accuracy, strength, speeds, sight. **Make a kind from a model** turns a model of your own into a new kind with its own body, settings and a sample behaviour to change: person-shaped (R6: it names the parts, makes the joints and welds), or **any shape** (a dog, a spider, a monster: it joins the moving parts, marks where it is hit, and takes its animations straight from the Animation Editor). See [docs/NPC.md](docs/NPC.md). |
| **Weapons** | Make a weapon, tune it and see where it sits. The weapon (or item) being edited is shown in the bottom right of the 3D view while the tab is open, held as the game holds it -- upright, barrel forward -- with the view swinging to and fro around its right side so the barrel keeps pointing right (drag to turn it). Pick any weapon module (a pack's `Weapons`, `ReplicatedStorage.Weapons`, or the selected one). **Preview** draws it where the game would: **Eyes** (the viewmodel's arms and gun from the camera, your head and torso faint), **Side** (the same from beside you; drag to turn, wheel to zoom) and **Body** (the third-person body holding it), posed by any of its animations at any moment, or played -- read keyframe by keyframe, so nothing needs Play. **Position** nudges `viewmodelOffset` (first person, on top of the player's own settings), `bodyOffset` / `bodyOffsetRight` / `bodyOffsetLeft` (the body's arms) and `holsterOffset`, seen live: while it is open the corner of the 3D view shows the weapon held, at the shape of a screen and placed by the engine's own viewmodel settings, turns to the view that shows what you nudge, and stays in sight however far the panel is scrolled (its own buttons change the view; **Gun only** brings the turning gun back). **Save** writes them in. **Stats**: every number as written in the module; change one and only that value is rewritten. **New weapon**: a whole module from a name and a kind (pistol, SMG, rifle, shotgun, LMG, sniper, melee) into a pack, with the selected Model (or a placeholder box) and its fire sound key in the pack's Sounds. **Ammo classes**: the engine's and the packs', each a button -- click one to load it into the form and change its name, short name, carry and box: a pack's own is saved where it is (**Save**, or **Remove** it), the engine's or another pack's is changed by putting the pack's own over it (**Put ... over it**, `replaces = true`); **New** empties the form, and **Add ammo class** writes a new one into a pack's `Ammo` module, checked first. Animating, in two steps: **1. Make it animatable** gives each piece of the weapon (a part or a Model in it) a role -- **Held** (the body the hand grips: the root), **Moves** (a Motor6D to animate: bolt, magazine, slide) or **Fixed** (welded) -- guessed from names and sizes, on the weapon's own model (a picked weapon or any selected Model); **2. Animation rig** builds the game's arms in the workspace with the weapon held exactly as in game and the camera at the eyes, and **Lock grip here** turns where you put the weapon into its `GripAttachment`. **Recoil**: the pattern drawn as a spray -- drag or nudge points, reshape it or start from a preset, save it -- and a switch for a camera kick on the first shot (the view only, so first-shot accuracy stays). **Animations & sounds**: the module's animation and sound ids, a row each -- paste an id and press Enter, Play, remove, or add one from a list. Charge-up weapons (`fireMode = "charge"`: hold to charge, let go to fire, with charge sounds and a charge time) come from the **Charge** kind and their settings show in **Stats**. **Bullet, shells, flash & scope**: its muzzle flash (on or off, colour, size, time, light, smoke, images -- or the model's own emitters in its MuzzleAttachment); spent shells thrown on each shot, each reload or both, at an event in its Fire or Reload animation picked from the ones it has (or at once), with a count, a delay and a model; whether its rounds fly or are hitscan, their speed, drop and life (with how far a round falls at 100, 300 and 600 studs), how they look -- a sphere, or the selected model copied into the pack's Assets -- their colour, trail and tracer rounds; and what alt fire does -- **aim down the sights** (every gun does; `ads`: its own zoom, time, look speed and spread), a scope, or never; a scope's zoom levels, an overlay picture (an image id, or a plain lens) or none, look speed, spread in and out, and a bolt action's out-after-each-shot. The scope animations (ScopeIn, ScopeIdle, ScopeFire, ScopeOut) are in **Animations & sounds**. **Balance**: every pack's weapons as text, a line a weapon (`Pack/Weapon: damage=36 fireRate=600 magSize=30 ...  # dps 360, kept up 230, mag 3s, 3 to kill 100hp (1 head)`) with a list of the fields at the top. **Write and open** puts it in `ServerStorage.GlacierWeaponBalance` and opens it: copy it out (to balance by hand, or paste to an assistant), paste the edited lines back over it, **Check** lists what would change (and any line it can't read: an unknown field, a value that isn't a number, a weapon that isn't there), **Apply** rewrites only the changed numbers in each module, one Ctrl+Z for all of it. A field left out is left as it is; one from the list added is set. **Whose numbers**: the buttons above it pick **Zombies**, **Multiplayer** (one set for all of its modes) or **Engine** (the weapon modules themselves, for everything else); a pack of yours with game modes has a button too. A pack's sheet (`GlacierWeaponBalance_<Pack>`) shows each weapon as that pack has it, and Apply keeps only what differs from the modules in its main mode's `Balance` module (`Gamemodes/<PackInfo's Gamemode>/Balance`), which its modes put on while they run (`Glacier.ApplyWeaponBalance`, taken off with `ClearWeaponBalance`) -- the weapon modules are not touched. An upgraded or kitted copy of a gun gets the same numbers, scaled as the copy is. `docs/balance/` keeps the sheets applied so far. See [docs/PACKS.md](docs/PACKS.md), Ammo and Animating a weapon, and [docs/BULLETS.md](docs/BULLETS.md). |
| **Bullets** | Turn what flies the right way round. Lists the models the game flies and throws out of guns (`BulletProjectile`, `Case`, and any a weapon's `bullet.model`, `shells.model` or `projectile.model` names, from packs' Assets), or the selected one; the preview places it exactly as the game does, with an arrow the way it goes, as a round, a case or a thrown thing, from the side or above. **Nose** picks the side that points along the arrow, **Flip** turns it end for end, **Auto** goes back to its longest side -- written on the model as `ForwardAxis`. **Shot test**: one shot of any weapon played out in Studio without Play -- full speed, slow motion, then both following the round and the case. **Textures**: every surface's impact images and the muzzle flash's. See [docs/BULLETS.md](docs/BULLETS.md). |
| **Gunsmith** | Every attachment and camo, each pack's and the engine's camos. Pick one and change it: an attachment's name, who it is only for (UserIds, or examples), slot, what it does to the numbers (a row each: times, plus or instead), the parts it hides, an optic's zoom, aim time and scope, a laser and light, a keychain's picture and chain; **Use selected** makes the selected Model its model; **Guns it goes on**: it can only be put on the guns you give it a place on -- **Put it on** a gun as it sits, or **Place it by hand** in a black room (an optic's AimPoint and a rail's Emitter as markers), **Take it off** again; the guns that can have it are marked ✓. A camo's picture, tile, tint, colour, material and how it moves, and **which parts of a gun take it**: each part listed, glass left bare by itself, and a switch per part (the `camo_ignored` tag). The preview in the 3D view's corner puts it on any gun you pick, placed as the game places it, a moving camo moving. **Save** writes the module; **New** makes one in a pack. **Levels**: the game's weapon levels (the curve, XP a kill, and what unlocks at each level, for every gun or one gun; [docs/WEAPON_LEVELS.md](docs/WEAPON_LEVELS.md)). The points they start from, and what goes on a gun, are in the Weapons tab, **4. Attachment points** (Guess all, or Place by hand with markers; Take it off; Any, None or only some per slot). See [docs/ATTACHMENTS.md](docs/ATTACHMENTS.md). |
| **Anims** | Makes an R6 animation out of an R15 one (everybody in Glacier is R6, and an R15 animation does nothing to an R6 body). Paste an id or a link and press **Load** (several at once, emotes too), or select animations in the Explorer and take those. Both play side by side in the panel: drag to turn them, the wheel to come closer, the bar to pick a moment, **Slow**, **Over each other**. **Fit** says what a bent arm or leg does, which parts it moves (Arms only, for something played over a walk), whether it loops and its priority. **Make** puts it in `ServerStorage.R6Animations`; **Publish** gives it an id to paste where animations go, and later publishes over that same id. See [docs/PACKS.md](docs/R15.md) |
| **Hooks** | What the packs in the place add to Dev Tools themselves: each pack with a `DevTools` module gets its own part of the tab, under its name, drawn by its own code (a pack not in the place adds nothing; **Add DevTools** gives one of yours a module to start from). The **Zombies** pack's: which guns are in the Mystery Crate and how often (the list follows packs being loaded or taken out), what each gun upgrades into (another weapon, or its own name and better numbers, with a preview of each), the power-ups' chance, length and which are on, and how each looks -- a mesh id in neon of its colour, with a shared size and glow; **See** puts one in the corner of the 3D view, **Show them where I look** puts all six in the world glowing and turning as in a game -- and the HUD's icons, each map's own crate list, and the special weapons (the gun each is made from, chain lightning or an air blast, and their numbers). Save writes the pack's `Gamemodes/Zombies/Loot`. Also puts a crate place, an upgrader, a trap (handle and zone) or a teleporter (pad, mainframe, destination, scene camera) down where you look. See [docs/PACKS.md](docs/PACKS.md), Dev Tools hooks, and [docs/ZOMBIES.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/ZOMBIES.md). |
| **Items** | The Weapons tab's tools for items (preview, position, animating, animations and sounds, stats), plus: **New item** (heal, material, placeable, held or gear); **New armour** -- worn gear with its slot, class bonuses, the set it is in and how it looks on the body (shirt, pants, t-shirt and accessory catalog ids; links paste fine), one box for its model; **Armour sets** -- the pack's `ArmorSets` module: pick the pieces, the bonus they give only all worn, and its description (warns when two pieces share a slot). **Recipe** (here and in the Weapons tab): what the picked item or weapon is made from -- inputs and counts from a search of every item and weapon, the station (or by hand) and how many it makes -- written into its `survival.recipe`. See [docs/CLASSES.md](docs/CLASSES.md). |
| **Check** | What would go wrong, before Play: what the pack install would strip or skip (scripts, engine names, stray folders, models with no module), modules with no world model, a `heldModel` nothing provides, systems with no Server/Client, vehicles `vehicle_spawn` cannot use, maps with no spawn or with loose parts, and anything tagged that is the wrong kind of thing or missing an attribute its tag needs. Click a finding to select it. |
| **Code** | Help writing code for Glacier and packs. **In the script editor**: autocomplete for the engine's names -- `G.` (the facade, each function with its own comment and whether it is server or client only), `ctx.`, `Config.`, and inside `On("`, `SoundKeyAt("`, `GetAttribute("`, `HasTag(x, "`, `GiveWeapon(p, "`, `SpawnNPC("`, `SetPower("` -- and, on a new line in a Behavior or a System, its hooks as functions to fill; warnings in Script Analysis where Studio allows it. **Check code** reads every pack's and map's scripts for names the engine does not have (a facade function, signal, sound key, cvar or hook), with the nearest real one; click to open the line. **Sounds**: add a sound key to a pack -- checked first (its name, each id, and whether it would take over a key the engine or another pack has, which needs Replace), previewed, then written into the pack's `Sounds` module as one line. **Snippets** to insert at the cursor or make the selection's Behavior. **Reference**: everything searchable. All of it read from the engine's own source in the place, so it matches whichever version is there. See [docs/PACKS.md](docs/PACKS.md), Writing code. |

Spawn arrows show which way each spawn faces, and every region its box,
while the panel is open.
Every change is one Ctrl+Z.

**A pack's own tags.** A `MapTags` module at the top of a pack lists the
tags its systems read, in the engine's format (`ReplicatedStorage.GlacierModules.MapTags`
documents the fields: `classes`, and `attributes` with `type`, `options`,
`default`, `required`). The Tag tab offers them and Check holds things to
them; `tools/check_place.py` makes sure each one is read somewhere in the
pack. [Entropy Station's](https://github.com/HuzzySnuzzy/Glacier-Entropy-Station/blob/main/src/ServerStorage/Packs/Entropy_Station/MapTags.luau) is the example.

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
    GlacierModules/           the engine's shared modules, Config.luau
                              (every cvar and console command) among them
    GlacierRemotes/           empty: the remotes are made in it at runtime
    GlacierContent/           folders of content: Camos, GlacierItems,
                              DefaultRegion; packs install theirs here at
                              boot (Weapons, Attachments, Items, ...)
    GlacierAssets/            models found by name: dev_nade; each weapon's
                              world model, R6Rig, Body, viewmodel at runtime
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
    Packs/                    content packs. None are here: the games are in
                              repositories of their own (below)
docs/examples/Base/           the old starter pack, to copy weapons and items from
                              (not built; the core content is the Glacier1 Base
                              Pack in PackList)
    Props/                    placeholder props to copy into maps
```

### The games

Each is a content pack in a repository of its own, that sits in a folder beside this one:

| Repository | |
|---|---|
| [Glacier-Enfrosted](https://github.com/HuzzySnuzzy/Glacier-Enfrosted) | Enfrosted, two games in one pack. **Zombies**: round-based survival with barricades, wall buys, perks, cards, companions, the Depot. **Multiplayer**: team deathmatch, free for all, hardpoint, domination, search and destroy, bots, two maps |
| [Glacier-Tycoon](https://github.com/HuzzySnuzzy/Glacier-Tycoon) | Iceworks: mine ice, race it home before it melts, build, be reborn |
| [Glacier-Entropy-Station](https://github.com/HuzzySnuzzy/Glacier-Entropy-Station) | Abiotic Factor in space: scavenging, crafting, building, needs |

```
some folder/
  Glacier/
  Glacier-Enfrosted/
  Glacier-Tycoon/
  Glacier-Entropy-Station/
```

| Open | for |
|---|---|
| `rojo serve` in `Glacier-Tycoon` (or another pack's folder) | Glacier and that game |
| `rojo serve` in `Glacier-Enfrosted`, or `rojo serve online.project.json` here | Glacier with Zombies and Multiplayer, for the main menu that has both |
| `rojo serve all.project.json` here | Glacier with all of them |
| `rojo serve` here | Glacier alone |

**Serve a project that has the packs your place has.** Rojo makes `ServerStorage` what the project
says, so Glacier alone, served into a place with packs in, can take them out of it.

**A pack that has moved stays in your place** where it was: Rojo leaves what it does not know in
`ServerStorage.Packs` alone. A place saved when Zombies and Multiplayer were packs of their own has
both there still, beside `Enfrosted`: move out what you made in them, then delete the two. Dev Tools'
Check tab says when a pack is there twice.

How it works, and a new pack of your own: [docs/PACKS.md](docs/PACKS.md#packs-in-repositories-of-their-own).

### Folder icons

Every Folder in the Explorer gets an icon and a tint for what it holds:
maps, packs, weapons, items, NPCs, sounds, music, effects, UI, materials,
modules, scripts, local scripts, remote events and functions, constraints,
junk, and plain instances. Dev Tools does it while you edit (on load, when
a folder is added, and when you click off one you renamed); the game does
it for what it makes while a test runs in Studio. The rules, icons and
tints are in `ReplicatedStorage/GlacierModules/FolderStyle.luau`:

- **Which kind:** a `GlacierFolderKind` attribute if you set one (e.g.
  `weapons`), else where it sits (a folder in `Packs` is a pack, one in
  `Maps` a map), else its name (`Sounds`, `Camos`, `NPCs`, `Old`...), else
  what is mostly in it.
- **Left alone:** a folder with `GlacierNoStyle` set, or one you gave an
  icon of your own.
- **Turning it off:** Plugins > Glacier: folder icons. Glacier: restyle
  folders does every folder again. `FolderStyle.TINTS_ON = false` keeps the
  icons without the colours.

ReplicatedStorage keeps only `Glacier` (the front door packs require) and
folders at its top: the engine's modules are in `GlacierModules`. Code that
needs one of them asks there --
`require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))`
-- or goes through `Glacier`. Remotes (RemoteEvents, RemoteFunctions and the
engine's Bindables) are made at runtime in `GlacierRemotes`, a folder the
build ships: `G.EnsureRemote(name)` makes one there, `G.Remote(name)` finds
it, and `ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild(name)`
works too.

Content goes in two more folders (`GlacierModules/Content` finds things in
them):

- **`GlacierContent`**: folders of content. The build's Camos, GlacierItems
  and DefaultRegion, and what packs install at boot: Weapons, Attachments,
  Items, Vehicles, PackSystems, PackSounds, PackAmmo, PackArmorSets,
  PackCommandModules, plus PowerGrids.
- **`GlacierAssets`**: models found by name. Each weapon's and item's world
  model (named after its class), R6Rig, Body, viewmodel, a pack's Assets,
  and the dev nade.

A folder or model of the same name at the top of ReplicatedStorage is still
found after these, so content you put there yourself in Studio keeps working.

## The hub

A public server is the **main menu**, in the style of Zombies' lobby:
MULTIPLAYER and ZOMBIES, each with official servers (found, or made when
there is none with room), a server browser and custom games with packs of
your choice; CLASSES, five kits of your own that work in both; the gunsmith
and options; the store and the barracks; and on F your friends, with their
ranks, to join, invite, or take along as a **party** from one game to the next
(`sv_party_max`). Bots are offline friends of whoever is playing, in their own avatars
(`sv_bot_friends`). Every match is a server of its own,
and leaving it comes back here. Credits, ranks, levels, unlocks and classes
are one save for the whole game.

In Studio, whatever you pick is played right there. `sv_hub` turns it off; a
place with Zombies (or any pack with a game mode) ticked to load at Play has
none, and plays that. Dev Tools > Hooks > **Multiplayer** gets a map ready for
all five modes. All of it: [docs/HUB.md](docs/HUB.md).

## Content packs

Weapons, items, maps and models come in packs: one Model holding each
module with its world model inside it. A pack in `src/ServerStorage/Packs/`
is installed at boot; a pack saved to Roblox is installed by listing its
asset ID in `Glacier1/PackList.luau`, or live with `pack_load <id>`.
`pack_list` shows what is installed. Format, publishing and the ownership
rule are in [docs/PACKS.md](docs/PACKS.md).

**The Packs page** (main menu > Packs, under Options) shows what the server
runs and lets the host or an admin change it:
- the game mode, from every mode installed, with each mode's `Description`
- the map, from the maps that suit that mode
- Start (two clicks), which loads the map and starts the mode on it
- the packs installed, plus any repo pack that is off, with an Install
  button that runs `pack_load` for as long as the server runs

Everyone else can only look. A pack installed any way while the page is
open -- its button, `pack_load`, a script -- puts its maps in the list at
once, on every open page. A mode that needs a particular kind of map
says so with `MapTag` (Zombies: `ZombieSpawn`), and only maps with that tag
are offered. A pack opens the page on its own mode with
`Glacier.OpenPacks("Zombies")`. The Zombies lobby's GAME MODE line opens it
too.
(`Player/PacksPage`, `Glacier1/LobbyServer`.)

**The map loading screen** (`Player/MapLoading`): whenever a map loads,
everyone sees its picture full screen, with its name low on the left and a
loading bar along the bottom. The picture is the map's `MapImage`
attribute, an image id; without one the screen is dark. The bar follows the
map's parts arriving on your client, but never finishes faster than
`sv_maploading_min` (3 seconds), and it moves in uneven steps the way real
loading does. Then it holds at full for a moment and fades.
- When the map is in is worked out by `ReplicatedFirst/MapArrival`: as many
  pieces have come as it has, or no more have for 1.25 seconds. A mode may
  put pieces of its map away as it starts (the Tycoon does with everything
  nobody has bought): the server counts the map again for four seconds after
  loading it, and nobody waits for what isn't coming.
- Joining, there is no second screen: the load screen below waits for the
  map too. This one is only seen then if you skip that.
- `Glacier.ShowMapLoading(name, [seconds])` (server) puts it up for a map
  that's already there. Zombies does this when a game starts.
- `Glacier.MapImage(name)` gives a map's picture; `Glacier.MapImage(name,
  "MapTopDown")` the one of it from above, if it has one.
- `cl_maploading 0` turns it off for you.
- `tools/art/map_image.py <map.model.json>` draws a repo map's picture from
  its own parts: a night view from above, with lamps glowing and windows
  lit. `tools/art/render.js` turns it into a PNG; upload that and set the
  id with Dev Tools' Maps tab (Picture).

**The load screen** (`ReplicatedFirst/LoadScreen`, drawn by `LoadLook` next
to it) covers joining until the
place is in and every pack has been installed on the server -- the game's
picture drifting behind falling snow, its logo, tips to read, a bar, the
pack being loaded ("Loading pack 12345... (2 of 3)") -- and has a **Skip**
button after a second (packs still coming arrive while you play). The
server says how it's going in attributes on ReplicatedStorage:
`GlacierPacksReady`, `GlacierPacksTotal`, `GlacierPacksDone`,
`GlacierPacksStatus`. Then it loads every asset the game will show or play
("Loading assets 120 of 640"): every mesh, texture, image, animation and
sound in ReplicatedStorage, the world, Lighting and SoundService, and the
ids that live only in modules -- each weapon's and item's sounds,
animations and images, and every sound key's -- so nothing pops in or
plays late. It waits 60 s at most (the rest keeps loading behind). Last it
waits for the mode to have started (`GlacierModeReady`, 8 s at most) and for
the map to be in ("Loading the map 40%", 40 s at most), so there is one screen
from joining to playing.
The same screen covers moving between servers (`Player/TravelScreen`). Its
pictures, name and tips: [docs/HUB.md](docs/HUB.md#the-loading-screen).

**Packs first.** On the server, NPC spawners spawn nothing until every pack
is installed (`GlacierPacksReady`, or 90 s), so a soldier is never made
before its pack's kind and gun are in; and an NPC spawned before then that
finds none of its weapons takes one up as soon as its pack arrives, rather
than staying unarmed. The gamemode and the start map wait for the packs
too.

## NPCs

Server-run characters that see ahead and hear close (so you can sneak up on
them), roam a patch, path round anything, and fight with real weapons or bare
hands. A pack defines a kind (`Glacier.DefineNPC`) and
`npc_create <kind> [count]` spawns them; the Entropy Station pack ships soldiers and
zeds. On a map, a part tagged `NPCSpawner` spawns them when players come
near (out of their sight), with dropdowns for when the dead come back and
whether they are put away when everyone leaves. Dev Tools' **NPCs** tab
dresses each kind and changes how it fights, without touching its code.
A game mode can steer one:
- `Glacier.OrderNPC(model, point)` sends it somewhere first, whatever it
  sees, and it still swings at anyone in reach.
- `Glacier.VaultNPC(model, to, via)` climbs it over a sill.

Zombies uses both to send each zombie to its own window. See
[docs/NPC.md](docs/NPC.md).

## Quick melee

**The same in every game mode, and with no pack at all**: no mode has numbers
of its own for it, and the same knife comes out whatever is in your hands.

V, or R3 on a controller (rebind it in Options > Keys), swings whatever is
in your hands, or your bare hands, like Call of Duty's knife. Third person
has no keyboard key of its own any more: it's the d-pad's right, or bind
one. The swing:
- stops a reload or a charge, ends a sprint, and holds the trigger for a
  moment
- hits the nearest player, NPC or training dummy within `sv_melee_range`
  (5 studs) in front of you, for `sv_melee_damage` (150: a player in one
  blow, a zombie on round 1 in one), once every `sv_melee_cooldown` (0.75 s)
- reaches through window clips but not walls
- leaves an impact everyone sees and hears, as a round does: blood on a
  body, or on a wall or floor in front of you that surface's particles, a
  small mark and its impact sound

**The knife comes out** (`Player/Knife`): the gun goes down out of view and
a knife comes up in your right hand, slashes across and goes away again --
on its own pair of arms, dressed as yours. `sv_melee_knife` (`Bayonet`;
where that is not installed, `Knife`) names the knife: that weapon's model is held and its `Melee` animation
(else its `Fire`) plays. No animation on it: its own model, swung by the
built-in motion -- a **swipe** (from the right, across to the left, the
blade pointing at what it cuts and its edge leading) or, when you lunge, a
**stab** (drawn well back, driven deep straight ahead, edge down). The
knife is turned at the hand to point that way whatever its model: its
`TrailTip` and `TrailBase` say where the blade points, its thinnest side
is its flat, and the side that faces down as the model lies is its edge
(a `KnifeEdgeFlip` attribute on the model says it's the other side). The
whole knife turns, through its grip, so one that hangs off an invisible
held part turns with it. Not installed: a built-in knife of boxes, the
same motion. Aiming drops while
the knife is out (and comes back if you are still holding aim), and the
gun goes all the way down. **A trail** follows the tip of the blade
through the cut: a thin line where the point went, from its `TrailTip`
a little way back toward its `TrailBase` attachment (Dev Tools' Weapons tab
> Knife trail, for a melee weapon: make them from the guess, select them
to move, or nudge them), or the game's guess: the end furthest from the
grip and a third of the way back. A weapon with a `Melee` viewmodel
animation of its own swings that instead (a rifle butt). A melee weapon in
your hands goes down like a gun does, and is the blade that comes up. With
empty hands the arms you see are your body's own (`avi_firstperson`), with
what is worn on them: they are out of sight until the knife is away again. Everyone else sees your right arm
swipe, or stab after a lunge (BodyPose's `Swipe` and `Stab` acts), with
the knife -- its own model -- and its trail in your hand.

**The lunge**, as Call of Duty's: anything you could hit in front of you,
in sight, past arm's reach but within `sv_melee_lunge` studs (9; 0 turns it
off) -- you are carried at it at `sv_melee_lunge_speed` (40), the view drawn
onto it, and the blade lands when you get there. Not at a teammate or a
companion, nor while prone, downed or flying.

The swing is the `melee_swing` sound key (three
knife swings, one at random); a blow on a body adds `melee_hit` (a
placeholder). `sv_melee 0` turns it off. With the mod menu's aim + melee
combo, the knife swings as the menu opens. A game mode hears where each
blow landed with `Glacier.On("MeleeHit", function(player, instance,
position, isBody) ... end)`: the body, or the part of the world in front
of you (Zombies' companion buys what you knife at).
Something killed this way has the `DeathCause` attribute `"melee"`.

**Whose knife:** a player's `MeleeKnife` attribute (a game mode sets it --
Zombies' map knife, a knife off a wall) is theirs, over `sv_melee_knife`.
A knife module's `meleeDamage` is what its blow does, in place of
`sv_melee_damage`.
(`Player/Weapons`, `Glacier1/MeleeServer`.)

## Walls, corners and stairs

You move as a box (`Player/Physics`), and it does not catch on what you
would brush past:

- **Corners.** A door frame, a trim or a pillar met up to `mv_cornerSlide`
  studs off (0.25) is slipped round at the speed you had; zombies, bots and
  NPCs do it too. 0 stops you dead at it, as Source does. A wall you are
  square to is always a wall.
- **Wall panels** a hair out of line with each other are one wall. So are its
  layers: going up a ramp or a stair beside a wall whose next layer up stands
  out over your head (a trim, a floor's edge, up to twice `mv_cornerSlide`), you
  slip past it and go on up.
- **Stairs.** Going down steps of up to `sv_stepsize` you are on the ground
  all the way: you can jump, stop and turn on any of them.
- **Wedged** between two faces too steep to stand on, you can stand there,
  and jump out.

`tools/test_movement.lua` runs the real thing over all of these, and the
tricks below.

## Movement tricks

Two that take timing, both on (`mv_tricks`) in the engine, in Zombies and in
custom games, where they are a rule of the game (**Movement tricks**).
Official Multiplayer matches have the bounces, and no downhill hops.

- **Downhill hops.** Jump as you land running down a slope and part of the
  fall becomes speed: steeper gives more, and each hop adds to the last.
  Flat ground and uphill give nothing; walking or standing on a slope is as
  it always was. The jump counts within `mv_hopWindow` of the landing, or
  `mv_jumpBuffer` before it.
- **Bounces**, as in the older Call of Duty games. Fall fast onto something
  too steep to stand on (41 to 70 degrees) **at a strafe angle** -- W+A, W+D,
  S+A or S+D held, or the stick between them, and going the way they push --
  and you are thrown up off it with all the speed you had. Run at it with W
  alone, or tap the side key as you land, and you only slide off: strafe the
  run up, or turn to that angle in the air. Nothing marks a bounce, no sound
  and no landing: it is a trick to find and to hit. Falling onto it at under
  `mv_bounceMinFall` you slide off, and riding along it is still a surf. A
  bounce breaks the fall: only the next landing can hurt.

A slope never gives or takes speed by itself: landing on one, you keep the
pace you had over the ground, in every mode. Jumping into one you could walk up
is landing on it, on the way up too: you run on. Only far faster than a run
(`mv_rampSlide`) do you slide up it and off the top, as in Source.

| Cvar | Default | |
|---|---|---|
| `mv_tricks` | true | both, on or off |
| `mv_hopDownhill` | 0.5 | share of what the fall gives along the slope; 0 none |
| `mv_hopWindow` | 0.08 | seconds after landing a jump still counts |
| `mv_bounce` | true | bounces |
| `mv_bounceMinFall` | 28 | studs/s down, at least (from about 5.5 studs up) |
| `mv_bounceScale` | 1 | times the speed you come off with |
| `mv_trickMaxSpeed` | 60 | the fastest over the ground either makes you; 0 no limit |
| `mv_rampSlide` | 45 | studs/s from which a jump into a slope slides up it; 0 never |

**In Multiplayer** each map has a place for one, and the same across the map:

- **Icebreaker:** sprint off the shed's roof onto the slab of ice off the bow
  (or the stern), and land on the containers over the lane.
- **Foundry:** sprint along the hall's catwalk and out of the upper window,
  slantwise, onto the steel plate leaning outside, and land on the wagon's
  roof.

**To try them:** Dev_Baseplate has a course west of the spawns
(`TrickCourse`). Lane 1 is a tower, a steel plate and a ledge higher than the
tower that only a bounce reaches (look 45 degrees off the lane and run up it
with W and a side key); lane 2 a long slope with distances marked past its
end. In the Depot, strafe off the lake's far shore over the rail and come
down on the steel sheet: it throws you into the pond.

**On your own map:** a box Part tilted 41 to 70 degrees, or a wedge tagged
`slope` that steep, with a drop of 6 studs or more in front of it and its
top edge not far above where players land on it. Mind what it lets them get
onto.

## Prone and downed

- **Crouch and prone are one key**: C on a keyboard, B (Circle) on a
  controller, CROUCH on a phone. A tap crouches (again: stands); held a
  moment (`mv_proneHoldTime`, 0.4 s) it goes prone, and from prone a tap
  crouches back up. X is free. In the air C is held, as ever: the
  crouch-jump, crouched until you let go (a quick tap lands you crouched).
  Settings > Keys > **Crouch key changes stance** (`mv_crouchStance`) off
  gives back a crouch key that only crouches, held or toggled
  (`mv_crouchHold`); prone then wants a key of its own (`bind x prone`).
  A saved profile with prone still on X is moved over once. Jump from prone or a crouch stands you all the way up
  first and then jumps (crouch pressed with the jump, or in the air, is
  still the crouch-jump); sprint from either gets you up and running
  (a crouch stays one with `mv_crouchSprint` on). You
  lie face down, arms out ahead with the gun, and crawl at `mv_proneSpeed`.
  Pressed in the air, it is done when you land (pressed again before then,
  it isn't); nobody lies down in water deep enough to swim in.
  `mv_canProne 0` turns it off.
- **Dive**: sprinting, hold crouch a moment (`mv_diveHoldTime`, 0.12 s; a
  tap still crouches), or press the `dive` key (Ctrl) or one bound to prone, and you throw yourself
  forward onto your front (at least `mv_diveForceForward` studs a second, or
  your run times `mv_diveSpeedScale`, with a hop of `mv_diveForceUp`) and
  land prone, sliding on what is left of the run. No steering and no firing
  in the air; letting go of crouch afterwards leaves you down. Into deep
  water, you come out of it swimming. On a
  controller hold B (Circle) while sprinting. `sv_dive 0` turns it off for
  a mode.
  Prone, a dive and a last stand all play the lying animations in `AnimDefs`;
  the engine tips the body over only by what the animation does not do itself
  (`Player/Lying`).
- **Downed** is a game mode's last stand: `Glacier.SetDowned(player, true)`.
  You lie on your back, propped up, legs out in front, and crawl at
  `mv_downedSpeed` (3.2) with your gun. You can't stand, jump or sprint
  until it's turned off or you respawn. Reviving and bleeding out are the
  mode's to decide. `downed` (cheat) tries it out.
- **A last stand** goes with it: `Glacier.SetLastStand(x, true)` on a player
  or an NPC, and a lethal hit puts them down instead of killing them (the
  `WentDown` signal); `Glacier.GetUp(x)` or `Glacier.Kill(x)` after. Down,
  you can't use anything. An armed NPC lies there as you do and keeps
  shooting (docs/NPC.md). A tagged use target with `UseNotFor` set to a
  UserId is hidden from that player (their own revive). Zombies revives
  this way ([docs/ZOMBIES.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/ZOMBIES.md)).

Prone has its animations (`AnimDefs.PUPPET`'s `Prone` and `ProneMove`, the
crawl playing at 1 at full crawl speed). Downed has none yet, so its limbs
are posed in code (`Player/BodyPose`); give `Downed` or `DownedMove` an id
and that animation plays instead. An animation that lays the body down
itself (its root joint turned flat, as one made in the editor is) isn't
tipped over again by the engine: the body is only lowered onto the floor.
Lying down, the held weapon's standing pose stays off the arms.

**Ground strafing** (`mv_groundStrafe`) is off now: a mode that wants the
trick turns it on.

**Grenades are thrown, not held**, as in Call of Duty: a grenade
(anything with `throwable`) can't be selected from the hotbar, the scroll
wheel or the hotbar wheel, which shows it dimmed. The grenade key (G, R1)
throws one from whatever is in your hands. `sv_hold_throwables 1` lets them
be held, as in CS.

**Reloads**: the Reload (and ReloadEmpty) animation is played at the pace
that makes it last the reload time, on your view and your body, so the mag
goes in as the rounds do. `reloadAnimFit = false` in a weapon's module
plays it as authored. Its sound plays at the same pace (faster with a
quicker reload), so the clicks land with the hands; shell-by-shell reloads
and their end too.

## Clips

Tags, as Source has them (Dev Tools' Tag tab offers both; on a Model or
Folder, every part of it):
- **`PlayerOnlyClip`**: a wall only players bump into. NPCs walk through it and
  route through it. Rounds, the camera, ragdolls and dropped things pass
  through it.
- **`NPCClip`**: a wall only NPCs bump into, and route round. Players walk
  through it. Rounds and the rest pass through it, and NPCs still see and
  shoot through it.

Make them invisible yourself (Transparency 1). Each is in a collision group
that only one side's movement queries meet (`MoveShapes`,
`MoveShapesServer`). Dev Tools' debug view draws them (*Player-only clips*,
*NPC clips*). A prop's `PlayerClip` brush (the `PlayerClip` attribute, as
Dev Tools' Props tab and Zombies' windows make them) is a different thing:
it stops players and NPCs, and lets rounds through.

**`DeathBarrier`** is a tag too: whoever touches it dies, for under a map or a
pool of lava (docs/MOVERS.md, Death barriers).

NPCs also keep off walls better: a route is planned from a step out from a
wall they are pressed against, and the straight-line check takes their
width, so they go round corners rather than into them.

**For a game mode's feel:**
- `mp_shiftsprint`: 1 makes Shift sprint for everyone while the mode runs,
  0 makes it the slow walk, -1 leaves it to each player. Theirs is
  `cl_shiftsprint` (Settings > Keys > Shift sprints): on as shipped, so Shift
  sprints and Alt walks slowly in every mode; off is CS's way round.
- `sv_movescale` scales everyone's pace.
- `sv_sprint_time` limits a sprint to so many seconds, Call of Duty style,
  with `sv_sprint_recharge` and `sv_sprint_min`. The `SprintTime` modifier
  stretches it per player.
- `sv_sprint_cancel`: firing or aiming ends a sprint (the key has to be
  pressed again); off, a gun does nothing until you let go of sprint.
  `sv_sprint_outtime` is the seconds after a sprint before a gun fires. A
  click made while it comes up counts.
- `sv_backspeed` and `sv_sidespeed`: your speed backwards and sideways, as
  shares of it forwards (Call of Duty: 0.7 and 0.8).
- `sv_ads_movespeed`: your speed aimed, times this; a gun's own is
  `ads.moveSpeed` or `scope.moveSpeed`.

  All of these, but Shift sprinting, are off by default. Multiplayer turns
  them on ([docs/MULTIPLAYER.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/MULTIPLAYER.md#how-it-feels)).

## Props

Tag a part or model `Destructible` and it takes damage and breaks -- glass
shatters, walls crumble -- and can come back after a while; tag it
`GlacierUse` and it gets a `+use` prompt -- which can need items, and use
them up (`UseRequires`, `UseConsumes`: "Keycard", "Battery x2"; counted in
the hotbar and a pack's bag). Either can carry its own code: a
`Behavior` module inside it with `OnUse`, `OnDamaged`, `OnBreak` and the
rest. Dev Tools adds one from a template. See [docs/PROPS.md](docs/PROPS.md).

**What players walk on: boxes and brushes.** The movement (players' and
NPCs') leaves meshes, unions and wedges lying in the map out of its
collision -- `mv_ignoreMeshes` and `mv_ignoreWedges`, both on -- and meets
Parts, props' `PlayerClip` brushes (Dev Tools' Props tab makes them) and
the flush brush a wedge tagged `slope` gets. Roblox's own physics
(ragdolls, shells, drops, vehicles), rounds and +use still meet the meshes
and wedges. Left as they are: anything unanchored, a Mover's parts,
anything with a Humanoid or in `workspace.Vehicles`, a part in a collision
group of its own, and anything tagged `WalkMesh` or with the attribute
`KeepCollision` (on it or a model above it). A ramp made of a wedge needs the `slope` tag to be
walked on. The wedge then stays as the look, with no collision of its own;
one put in unanchored (Studio's default) is anchored in play, or it would
fall out of the map, leaving only its brush.

**Or on the mesh itself.** Select a building, a rock, a whole imported map (or
the model or folder it is in) and press **Walk on mesh** in Dev Tools (Tag tab,
CREATE; the Props tab has it too): players and NPCs then walk, surf, hop and
bump into its own shape, stairs, arches and rooms included. Press it again to
undo. It sets two things you can also set by hand: the tag `WalkMesh`, and
`CollisionFidelity` to `PreciseConvexDecomposition` -- as a `Box` or `Hull`
Roblox fills doorways in, and the Check tab says so. `mv_ignoreMeshes 0` does it
to every mesh in the map, as they are. Worth knowing:

- Faces steeper than about 41 degrees are not stood on, as with parts. Bumps
  and steps up to `sv_stepsize` are walked over; spikes steeper than that stop you.
- Boxes stay the cheapest and the smoothest: use them for clutter (chairs, pipes,
  plants), and for a jump or a surf ramp that has to be exact.
- A mesh of a whole map is better cut into rooms or halls: a player is only
  checked against the ones whose box they are in.

## Regions

Boxes of any size, made on the Dev Tools Regions tab, with a name and their
own lighting, atmosphere, sky and ambience, faded in as you enter -- and
their own gravity (0.16 for the Moon, 0 for none), temperature (21 degrees is
comfortable; a cold one shows people's breath, then freezes bodies and guns, a hot one
looks and feels it)
and air (none: Entropy Station's breath runs out). A map has a default region under the rest, and
the engine has one under every map (`ReplicatedStorage.GlacierContent.DefaultRegion`,
ambience ids empty until you set them). Entropy Station shows a region's
name as you come in. See [docs/REGIONS.md](docs/REGIONS.md).

**Weather** over it: `Glacier.SetWeather({ fog = {...}, ground = {...},
fadeIn, fadeOut })` (server) rolls a fog in on every screen, eased in over
the region's look, with mist drifting along the floor, and `SetWeather(nil)`
rolls it back out. `SetWeather("downpour")` brings heavy rain, with splashes
and drops on the lens; where it is freezing it falls as snow
(`Glacier.SetTemperature(-15)`, or a cold region). A Zombies map keeps one
weather, its `Weather` attribute (docs/REGIONS.md, Weather over it).
It brings its own clouds, and blows harder than the map's own **wind** (a light
breeze, or its default region's `World_Wind`), which moves the clouds and the
grass, slants the rain, and carries smoke and dust out of doors
(`Glacier.SetWind(20, 90)`, docs/REGIONS.md, Wind). Dev_Baseplate has a board of
buttons to shoot, ahead of the spawns, that set all three.

## Lighting

Realistic by default, from `default.project.json`:
- **Future lighting:** sun and moon shadows, lights that light rooms.
- **A dim indoor ambient:** a room is as lit as its lamps make it.
- **An Atmosphere:** haze, and the colour of the distance.
- **A sky.**
- **A light grade:** bloom, a little contrast, a warm tint, faint sun rays.
- **Roblox's 2022 materials.**

`light_preset <name> [seconds]` sets a whole look, eased over the seconds
given:
- **times of day:** `day`, `dawn`, `dusk`, `night` -- each sets everything,
  the air and the grade too;
- **weather and more:** `foggy`, `clear`, `dark`, on top of the time.

`light <property> <value>` changes one thing (`light` alone lists them all),
and `light_reset` goes back to the place's own. From a script:
`Glacier.LightPreset("dusk", 5)`. Regions fade from this as their base.

The place's Technology (Future) is set when Rojo **builds** the place. It
cannot be set by a script, so syncing into an open place with Rojo's plugin
leaves it as it was. Set Lighting > Technology to Future in Studio once.

**Glare and lens flares** (Player/Flares) come from lights a map tags
`LightGlare` (a glow, a bright core, starburst rays and a streak where the
light is, and a veil when you look straight in) and `LensFlare` (ghosts
across the screen -- iris shapes, rings, soft discs -- and a rainbow halo
when you look right at it). Hidden lights fade out behind walls and dim
through glass. A part with **CastShadow off** hides no light: glare and
flares shine straight through it (a lamp's shade or fitting, a fake
window). Per light: `FlareStyle` (`default`, `anamorphic` for a long
blue streak and wide ghosts, `soft` for a lamp that should not dazzle),
`GlareSize`, `GlareRays = false`. Players turn them down with `r_glare`,
`r_flare` and their `_scale`s.

**The sun and the moon** glare too, with no tag: the sun with rays,
a streak and lens flares, the moon with a soft glow. Each shows where
Lighting puts it while it is up, fades at the horizon and through haze and
cloud, and is hidden by whatever is in the way (`r_sun_flare`,
`r_sun_scale`, `r_moon_scale`). **Lens dirt** (`r_lensdirt`,
`r_lensdirt_scale`) is dust, smudges, scratches and dried droplets on the lens (one picture,
`dirt.png`, drawn by `tools/make_lensdirt_texture.py`; no picture set, no dirt) that stay
invisible until a bright light or the sun is in view. Then the ones near it
light up in its colour, so the dirt follows the light across the screen.

They draw best with their pictures. `assets/flares` has them (made by
`tools/make_flare_textures.py`): upload them (View > Asset Manager > Bulk
Import), copy each one's asset ID, and paste them into
`ReplicatedStorage/GlacierModules/FlareImages.luau`. Any left empty is built from plain
shapes instead, so nothing breaks before they are in.

**Hurt, blood and heat** (Player/LowHealth, Player/Gore, Player/BarrelHeat,
Player/Outlines), all on each screen only:
- **A hit** flashes the edges of your screen red, as hard as it hurt.
- **Low health** (below `cl_lowhealth_at`, 40%): the edges go dark red and
  pulse with a heartbeat that quickens near death; the colour drains and
  what you hear goes muffled. The heartbeat is SoundKeys' `heartbeat`: a
  loop (`loop = true`) plays all the while, louder and quicker the lower
  you are; without `loop`, it is played once a beat.
- **Blood**: a hit sprays the wall or floor behind the body, and a body
  that dies leaves a pool where it lands. Like blast marks, a splash
  WRAPS: cropped to the face it lands on, and carried on across the floor
  where a wall meets it, or over the edge of a ledge, as one unbroken mark
  (Player/SurfaceMark). Pools only crop: blood does not climb walls. It fades after `cl_blood_time`;
  `cl_gore 0` is none. Training dummies (and anything with `NoBlood`) do not
  bleed; `BloodColor` on a puppet changes the colour. Its pictures are in
  `assets/blood` (`tools/make_blood_textures.py`): upload them and paste the
  ids into `ReplicatedStorage/GlacierModules/BloodImages.luau`; without them it is drawn
  from round blobs.
- **Gore** on a killing blow (`sv_gore`): a headshot that kills can take
  the head off (`sv_gore_head`, 75%: gone in a burst, with whatever it
  wore), a blast that kills limbs (`sv_gore_limbs`, each 50%) and
  sometimes the head, a kill to an arm or leg doing `sv_gore_limb_damage`
  (25) that limb half the time, torn free and thrown, and a kill to the
  body doing `sv_gore_burst_damage` (120) a limb with it. Chunks fly and
  blood spurts from where it was. The server decides it once, so every
  screen sees the same body. **Corpses** too: a shot to a corpse's head or
  limb can take it the same way, and a blast near corpses throws them and
  tears limbs off, likelier the nearer (each screen its own: its ragdolls
  are its own). `cl_gore 0` shows none of it. **No blood at all**: `sv_blood 0`
  for a whole game (a pack's mode can set it: the Tycoon does), or the player's
  own setting, "Blood" (`cl_blood`). NPCs only, unless
  `sv_gore_players`. Corpses, NPCs and dropped things are never a ceiling
  to the camera, nor in a third-person camera's way.
- **New here**: a first-time player is shown round, a card at a time: the main menu, the
  dial, what they carry, the camera, getting about, each with its key or button. Once per
  player (`cl_tutorial`, `sv_tutorial`); a pack adds cards of its own
  (docs/PACKS.md, Showing a new player round).
- **Hot guns**: smoke from the muzzle after a long burst, and the barrel
  glows, fading back from the muzzle (docs/BULLETS.md, Barrel heat).
- **Outlines**: what your use key would use is outlined, turning gold as
  you hold it; teammates are outlined through walls in co-op or on your
  team (`cl_outline_use`, `cl_outline_team`).
- **Names over heads** (`cl_names`): emblem, clan tag and name. Your own
  side's in pale blue whenever they are in view, fainter behind a wall or far
  off. An enemy's in red, only with a clear line to them (no wall, no smoke)
  and either within `sv_names_near` (30 studs) or under your crosshair, up to
  `sv_names_range` (300). Bots playing as players have theirs. A mode sets
  `sv_names` to `all`, `friends` or `off`; Zombies and Entropy Station draw
  their own. **Your Roblox friends** have FRIEND beside their name, and it in
  green, here, in Zombies, on the scoreboard and in the lobby
  (`cl_names_friends`; `GlacierModules/FriendMark`). One who is against you
  stays red: green is never somebody to shoot.

Settings > HUD and Settings > Effects have each of them.

## The HUD

Bottom right is the engine's **instrument** (The device,
below) wherever no game mode has one of its own; until its picture has an id, or
with it switched off, the magazine is drawn there round by round (rifle rounds, pistol rounds, shells, a rocket), one gone as each is fired and back
as you reload; the count, red as it runs low; rounds you pick up; your grenades; and the gun's
name, ammo and level for a moment as you take it up. Low, it says so under
the crosshair: Press R to reload, Low ammo, No ammo. Bottom left, health and
armour. Along the bottom, **what you carry** (`Player/Hotbar`): a box for each slot with the
thing itself in it, its own 3D model, whatever weapon or item it is; its key, its
rounds or how many; the one in your hands lit and raised, its name over it. It comes up
as you switch and goes again (`cl_hotbar_fade 0`
keeps it up; it stays on a touch screen, with more than five slots, and where a mode sets
`sv_hotbar_keep`).
Prompts read "Hold F to open the crate  [Cost: 950]".

**Its pictures are plain ones, for any game** (`GlacierModules/HudKit`,
`assets/hud/kit.png`): dark glass with a light edge for slots, panels, bars, key caps and
what words lie on, and 36 icons (hand, pick, guns, knife, grenade, shield, helmet, heart,
torch, medkit, food, tool, box, key, flask, dynamite, sled, drone, coin, gear, map pin, lock,
star ...). `HudKit.Plate(parent, "slot", props, colour)` and `HudKit.Icon(image, "flask")` draw
them in a pack's own HUD. An item shows one of the icons in place of its model with
`icon = "flask"` in its module, or an uploaded picture with `icon = 1234567`. Without the
sheet (`SHEET = 0`), plain shapes much like it stand in. On the HUD that leans as you look
round (a `HudMount`) a plate is drawn as one whole picture, since a picture stretched in nine
pieces shows its cuts when it is turned: make it about the shape it is on the sheet. A bar's
fill is `HudKit.Share(plate, 0.4, size)`: a frame that clips it clips nothing once turned.

Zombies keeps its brush strokes and blood; those, the rounds and the figures are another picture,
`assets/hud/hud.png` (`tools/make_hud_texture.py` draws it): upload it and
put its id in `GlacierModules/HudImages` (`SHEET`). At 0, plain shapes stand
in. The same module has its font and colours (`Look`), which the Zombies HUD
uses too. A gun's module can say which round it shows: `hudRound = "shell"`
(pistol, rifle, shell, big, rocket, rod, knife).
`tools/art/hud_examples.py` in Glacier-Enfrosted draws the HUD as its code lays it out.

**It hangs in front of you** (`GlacierModules/HudMotion`): it lags a little as you
look round and swings after you, leans as you strafe, drops as you jump and bounces
as you land, jumps at you with each shot, and is thrown about by what throws
your view about. Half as much down the sights; still when you are, and not moved
by your steps, so it reads as well at a run. **How much**
is `HudMotion.STRENGTH` (0.25; at the top of the module) for the whole game, times
each player's own Settings > HUD > HUD movement (`cl_hud_motion`, 0 to 2; 0 off);
none with Roblox's Reduce Motion. A pack's HUD can hang there too:
`Glacier.HudMount`.

**The device** (`GlacierModules/HudDevice`): ammo and d-pad in one, a ball of
energy in the middle and a pouch for a card on top, frozen over. Zombies uses it
([docs/ZOMBIES.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/ZOMBIES.md), The d-pad). **The hologram**
(`GlacierModules/HudHolo`) is the other look of it, thin light and no ice:
Multiplayer's ([docs/MULTIPLAYER.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/MULTIPLAYER.md#on-the-screen)). Any mode can put up
any of them with its own things on it: `Glacier.HudDevice`
([docs/PACKS.md](docs/PACKS.md)). How big is `SIZE` at the top of each module,
times each player's Settings > HUD > Ammo device size (`cl_hud_device_size`, 0.6
to 1.6).

**The instrument** (`GlacierModules/HudSteel`, put up by `Player/CoreDial`) is the
engine's own, in every game whose mode has no device: a field instrument, worn
paint on steel.
- **Counters**: what is in the gun and what is left, on wheels that roll round to
  it. Red when it is low, and a lamp blinks; the sign for no end when there is none.
- **The slot** under them holds the rounds, of the kind the gun fires. They feed
  along as you shoot and drop in as you reload; a long magazine has one stand for
  several.
- **Label tape** with the gun's name, and two pockets: lethal and tactical.
- **The compass** turns as you do and swings past before it settles; the red arrow
  is north. A shot shakes it, a hit knocks it. Still with the HUD's movement at 0.
- **Its four keys** are your d-pad as it is now: scores up, drop down, third person
  right, the torch left (new: d-pad left was free). Each shows what is really bound
  there, with its keyboard key if you play on one, and its lamp is up while the
  thing is on. A pack's command brings its own picture
  (`Input.DefineCommand(cmd, { icon = "bag" })`).

Settings > HUD > Instrument (`cl_hud_dial`) puts the plain ammo back. Tested by
`tools/test_hudsteel.lua`.

Nine pictures to upload:

| Picture | Drawn by | Its id goes in |
| --- | --- | --- |
| `assets/hud/kit.png` | `tools/art/kit.py` | `GlacierModules/HudKit`, `SHEET` |
| `assets/hud/dial.png` | `tools/art/dial.py` | `GlacierModules/DialImages`, `SHEET` |
| `assets/hud/core.png` | `tools/art/core.py` | `GlacierModules/DialImages`, `CORE` |
| `assets/hud/hudfont.png` | `tools/art/hudfont.py` | `GlacierModules/HudFont`, `SHEET` |
| `assets/hud/holo.png` | `tools/art/holo.py` | `GlacierModules/HoloImages`, `SHEET` |
| `assets/hud/steel.png` | `tools/art/steel.py` | `GlacierModules/SteelImages`, `SHEET` |
| `assets/hud/medals.png` | `tools/art/medals.py` | `GlacierModules/MedalImages`, `SHEET` (docs/MEDALS.md) |
| `assets/hud/medals2.png` | the same | the same, `SHEET2` |
| `assets/hud/buttons.png` | `tools/art/buttons.py` | `GlacierModules/ButtonIcons`, `SHEET` (docs/CONTROLLER.md) |

Without the first two the ammo above stays in Zombies (which draws a plain cross
beside it); without `holo.png` it stays in Multiplayer, without `steel.png`
everywhere else. Without `hudfont.png` the
lettering is the HUD's plain face, and without `buttons.png` a controller's buttons
are written by name.

**Lethal and tactical.** A grenade is lethal unless its module says
`throwable = { tactical = true, ... }`; the device has a pocket for each.

**The minimap**, top left (`cl_minimap`; `Player/Minimap`): the map's own
parts seen straight down by an orthographic camera, turning with your view
(`cl_minimap_rotate 0` keeps north up), gliding a tenth of a second behind it
(`cl_minimap_smooth`, 0 to 0.5 s; Settings > HUD). What starts over your head is left
out -- roofs, ceilings, the floor upstairs -- and comes in as you go up. The
higher a thing stands the lighter it is. You are the yellow arrowhead; your
side are blue chevrons, held at the edge when they are off the map, an orange
cross when down; an enemy is a red blip for two seconds where they fired;
objectives have their letters. In Zombies the perk machines are on it by their
own pictures and the guns on the walls by a rifle in chalk, faint while they
are on another floor. Under it is the name of the place you are in: the
`DisplayName` of its region (Dev Tools, Regions; one with a name and nothing
else changes nothing else; `cl_minimap_zone 0` hides it). Dead, it follows a
team mate you watch, never whoever got you.

Every icon takes any colour: in Settings > HUD, or `cl_minimap_color_me`,
`_team`, `_down`, `_enemy` and `_guns` with `r g b` in the console. A Color3
attribute `MapColor` on a perk machine or a wall buy gives that one its own
(Dev Tools, Tag tab). The pictures are one sheet,
`assets/hud/map_icons.png` (`tools/make_map_icons.py`), its id in
`GlacierModules/MapIcons`; without one, shapes and letters stand in.

`cl_minimap_size` (px) and `cl_minimap_range` (studs across) are in Settings >
HUD. A mode sets `sv_minimap` to `all`, `friends` (no enemies) or `off`
(Entropy Station has none) and marks things with `Glacier.MinimapMark`. Tag a
part or model `NoMinimap` to leave it out. Terrain is not drawn: a
ViewportFrame can't show it.

## Movers, doors and triggers

Tag a part or model `Mover` and it moves on a path -- there and back, on
use (doors, lifts with call buttons), or turning -- the same on every
screen, and whoever stands on it rides it. Tag a part `Trigger` and its box
runs code while someone is in it: a hazard that hurts, a message, anything
its Behavior does. A door, and any usable thing, can keep its state in the
world's save (`SaveState`). Doors make sounds as they open, close, refuse
and unlock (placeholder keys in `SoundKeys`, swappable per door). Dev Tools'
Tag tab makes all of them in one press. See [docs/MOVERS.md](docs/MOVERS.md).

**Upside down.** `sv_upsidedown 1` (a cheat, the server's) turns gravity over
for everybody: they fall up and walk on the ceilings, body, view and all. For
one player, a trigger does it as they walk in and another puts them back
(`TriggerUpsideDown`: `on`, `off`, `flip`, `inside`), or a script does
(`Glacier.SetUpsideDown`). See docs/MOVERS.md, Upside down.

## Gear on the body

Every player's body shows the weapons they carry but aren't holding
(`BodyGearServer`, `GlacierModules/BodyGear`): a long gun slung across the
back (a second crossed over it), a pistol on the right thigh, a knife on the
left, as copies of the held model, so camos and attachments come along.
Anything else goes on with `Glacier.WearOnBody(plr, name, model, { at =
"back_shield", offset, sound, jiggle })` and off with `WearOnBody(plr,
name, nil)`. On every screen they swing a little as the body moves, get a
knock on each step and rattle quietly while it runs (`Player/GearJiggle`).
In first person what's on your back stays hidden with your torso; a pistol
on your thigh shows with your legs. NPCs wear theirs the same way: a kind's
`carry` list, or a pistol from its weapons on its hip while it holds a long
gun, and the gun it had before `Glacier.ArmNPC(model, class, { keep = 1 })`
(docs/NPC.md, Fighting).

**Putting one away and drawing another** shows on bodies too
(`Player/HolsterDraw`): when someone swaps guns, their right hand carries
the old one to where it is carried and seats it -- up beside the shoulder
and behind for the back, down the thigh for a pistol, across the belly for
the left hip -- then goes to the new one there, takes it by the nearest
place (a pistol's grip, a slung rifle's nearest end) and brings it up in
front of the chest, turning it into the grip. The left arm drops while the
right works and comes back with the gun; a quiet rattle as each is seated
and taken. Done by hand over the animations, so any gun has it, and the
weapon's Equip animation still plays as the arms are handed back. Not while
lying down, downed, climbing, swimming or sitting; `avi_holster_anims 0`
(Options, Advanced, Bodies: Holster and draw) turns it off.

A weapon's own say, in its module:

| Field | Meaning |
|---|---|
| `holster` | `"back"`, `"hip_right"`, `"hip_left"`, `"back_shield"` (flat on the back, over a slung gun) or `"none"` (`false`). Unset: by its sort |
| `holsterOffset` | a CFrame on top of the spot |
| `holsterSound` | its rattle on each step: a sound key or asset id (unset: `gear_rattle`; `""`: none) |
| `holsterJiggle` | how much it swings, times (1; 0 still) |
| `HolsterAttachment` | an Attachment in the model: exactly how it sits (its -Z the gun's front) |

**Dev Tools** (Weapons tab, Preview): the **Holster** view shows it on an
R6 body from behind; nudge `holsterOffset` in Position like the other
offsets, and pick its **Holster spot** there.

`avi_holsters 0` turns holstered guns off; `avi_gear_jiggle` and
`avi_gear_sounds` (advanced settings) turn the swing and rattle off on your
screen, and `avi_gear_jiggle_scale` (How much gear swings) scales every
piece's swing at once, live: 2 twice as much, 0.5 half. A spot can be moved or added with `BodyGear.SetPoint(name, part, cf)`.

**Tails.** An accessory called "Tail" worn on the hip (Waist) or the back
(Back) sways: it trails as the body runs, swings on when it stops, comes
round late when it turns, lifts in a fall, and wags a little standing. On
players, bots and NPCs, R6 and R15. Nothing to set up: the name is the
accessory's own or the catalog's (a ponytail or a tailcoat is no tail).
Any other accessory a pack puts on a body does the same with the attribute
`Sway` (1 as much as a tail, 0.5 half; 0 keeps a tail still), given before
the body is dressed or with `WornMarks.Mark(body)` after. `avi_tail_sway`
(Settings, Bodies: Tails sway) is how much each player sees, 0 to 2.
(`GlacierModules/Tails`, `Glacier1/WornMarks`, `Player/WornSway`.)

**Ears.** An accessory called "Ears" worn on the head (cat ears, fox ears,
bunny ears) moves: flicks now and then, one side lower than the other, pricks
up while standing, lies back at a run, bounces at a landing and comes round
late when the head turns. A pair is mostly one mesh and moves as one; a hat or
hair with ears on it moves whole, so only a third as much. Earrings and
earmuffs are none, nor are gears or teddy bears. `avi_ear_move` (Settings,
Bodies: Ears move), 0 to 2. (`GlacierModules/Ears`.)

**Held in the hand.** An accessory an avatar carries in its hand (a sword, a
cup, a plush) is out of sight while the body holds a weapon or an item, and
back when its hands are empty. In first person you see it then too, in your own
hand, with whatever else is worn on your arms (a glove, a bracelet, a watch);
hats, hair and what is on your back stay hidden, as the camera is inside them.
A weapon's or a card's arms never wear one. It is known
by where it hangs and its shape: on an arm, about the hand, and more than a
glove, a sleeve or a bracelet is; and by its name, its own or the catalog's.
Wrong about one? The attribute `HandHeld` on the accessory, true or false.
`avi_hide_handheld 0` leaves them all in view. (`GlacierModules/HandHeld`,
`Player/HandsFull`.)

**Held in view, not in the hand.** A weapon with `viewHold = { at, arms,
jab, raise }` -- a shield -- is put in first person where `at` says (a
CFrame from the eye: x right, y up, z back), the view's bob and sway on
top, not where the hand and its animations would take it; `arms = false`
hides the bare arms while it's out, `jab` is how far a Fire shoves it
forward, `raise` how long it takes to come up when drawn (Player/ViewHold).
`ads = false` keeps anything from aiming down its sights.

**Damage guards.** `Glacier.AddDamageGuard(fn)` gives a game a say over every
hit before it lands -- `fn(body, amount, opts, player)` returns what lands (0
stops it, nil leaves it) -- and returns a function that takes it off. The
Zombies shield is one.

**Pockets.** `mp_slots_shown` shows only the first slots on the hotbar and
the controller's wheel, and lets only those be taken with their keys and
the scroll wheel; the rest are pockets (Zombies keeps its grenades in the
5th: G still throws them). With `mp_slotrules free`, what is thrown goes in
a pocket first, and nothing else ever does.

## Jump pads

A part tagged `JumpPad` throws whoever steps on it along an arc you shape,
the same every time (as the pads that fling you across a map in a certain
zombies game): a cubic curve from where you stand on it to its `Landing`
attachment, bent by its `Curve1` and `Curve2` attachments. Dev Tools'
**New jump pad** (Tags tab, Create) makes the pad and all three, 40 studs
on; drag the attachments about, and the debug view's Jump pads layer draws
the flight. Without the two Curve attachments it's a plain arc, `Height`
studs over the higher end.

- `Who`: `Both` (default), `Players` or `NPCs` -- zombies and soldiers are
  NPCs.
- `Time` (1.2): seconds the flight takes. You're carried along the curve
  through whatever is in the way (so draw it clear), a little of the
  flight carries into the landing, and the landing never hurts.
- `Charge` (0): seconds someone must stand on it before it goes, like a
  water jet building up. 0 throws you the moment you step on.
- `ActiveFor` (0): once charged, seconds it throws anyone who steps on (0:
  only those on it when it went).
- `Cooldown` (0): seconds it rests after throwing.
- `Opens`: for a game mode, the area it lands you in, when only pads go
  there. In Zombies that zone comes alive once someone lands in it.
- `LaunchSound`: an asset id for the throw (the `jump_pad` sound key
  otherwise). Children named `JumpPadFX` (particles, a beam, a light, a
  sound) switch on while it charges and is live.

A player is thrown from their own screen (`Player/JumpPadRide`, in
`Player/Physics`); an NPC by the server (`JumpPadServer`, the NPC
server's `API.Fly`), landing and finding its way from there. **NPCs plan
routes over pads** (docs/NPC.md, Jump pads), over several if that's the way:
they walk onto one, are thrown and carry on, and somewhere only a pad reaches
is somewhere they can follow you. One that's just walking across a pad isn't
thrown, unless the pad is for `NPCs` alone. The server
runs each pad's state (`JumpPadState`: ready, charging, active, resting,
until `JumpPadUntil`).

## Conveyors, slides and ice

A part tagged `Conveyor` carries whoever stands on it the way its front
faces, up and down slopes too: `Speed` (8 studs a second; under 0 runs it
backwards). You keep full control: its pace is added to yours. With
`Slide` on it's a slide -- you go prone and slip along it, and get up at the
end. Dev Tools makes both (Tag tab, Create) and draws an arrow over each the
way it runs. All of it: docs/MOVERS.md.

Any part's own friction counts underfoot, below plastic's (0.3): the `Ice`
material, or a part with CustomPhysicalProperties at 0, is slippery to stop
on and slow to get going on (`sv_surfacefriction`; `mv_minSurfaceFriction`,
0.1, is the least grip anything has).

## Power

Each region can name its power grid (`Power_Grid`); every region with the
same code shares it, so cutting a grid blacks out all of them at once.
Breakers (all must be on) and generators (one must run) decide it, and can
be broken and mended with items; scripts can cut it too. With no power,
lights go out and emergency lights come on, `NeedsPower` doors and buttons
refuse, powered lifts stop mid-way, laser fences (`PowerHide`, `NeedsPower`
triggers) go off, and the place goes dark for whoever is in it. See
[docs/POWER.md](docs/POWER.md).

## Classes

Your class comes from what you hold and wear, as in Terraria: melee, ranged,
rogue, healer and engineer. Each weapon fights as a class, and worn gear
adds that class's bonuses (`Glacier.SetClassBonus`). Weapons with a
`projectile` throw or fire something that flies. A healer's bolts heal
allies and hurt anyone else; a rogue's stealth meter makes a stealth strike.
An engineer's drones fly tagged routes by A*, take materials from a depot
and build turrets that shoot hostile NPCs. See
[docs/CLASSES.md](docs/CLASSES.md).

## Settings

The Settings panel looks like a military shooter's front end: it fills the
whole screen (laid out for 1280 x 760 and scaled to yours) over the blurred
game, SETTINGS big at the top, the pages as tabs
along a strip with arrows either side (the one you're on in orange; Q / E or
LB / RB for the next), the settings down the page with their names in bold
condensed capitals on the left and their values beside them -- ON / OFF and
choices as words, sliders as a row of blocks with the number -- and the row
you're on lit orange. Under the page, a line on what it does (and what it
depends on, or why it's locked), with its console name, value, default and
range, a live readout where a number means more than it says (sensitivity as
a turn per mouse step and its CS / Source equivalent, field of view side to
side on your screen, interpolation against your ping), and a reset. Along
the bottom, the keys: BACKSPACE Back (ESC too; Backspace still deletes while
you type), Q E Page, / Search, R Reset to default and
Reset page (B, LB RB, Y and X on a controller). Angled lines frame the top
and bottom.

- **ADVANCED: OFF** (the footer's switch, L3 on a controller;
  `cl_settings_advanced`, kept with your settings) shows only the everyday
  settings on each page: sensitivity, field of view, crosshair, volume,
  the effects that cost the most and so on, plus every key bind. The rest of a
  page, and the Spectating, Network, Developer and Every setting pages,
  appear with it on. Each page ends with how many more it has (click to
  show them), and search still finds every setting.
- **Changed settings** get an orange dot (click it to put that one back), and
  each page's tab shows how many it has. The **Changes** page lists
  every one with its value and default, says whether your settings are being
  saved, and can reset everything.
- **Everything about the body** -- the puppet, your avatar, what it wears, how it
  falls -- has a console name that begins with `avi_`: [docs/AVATAR.md](docs/AVATAR.md).
- **Search** (`/` or Ctrl+F) finds any setting by name, description, console
  name or bound key, across every page.
- **Keys**: each key is a chip; click one to remove just that key, or `+` to
  add one. Binding a key another action had says so, and says when that
  leaves the other action with no key.
- **Every setting** lists each client cvar by console name, so nothing is
  reachable only through the console. Server-owned values are shown
  read-only, not as switches that do nothing.
- A crosshair code (console commands) can be copied to share and pasted to
  apply; only crosshair cvars in it are used. The crosshair is white by
  default.
- **The crosshair is for things you aim**: a gun, a wand, a grenade in the
  hand or being thrown. Empty hands, a blade, fists, a shield, a bandage: it
  fades out (hit markers still show). A weapon's module can say otherwise
  with `crosshair = true` or `false`.
- **Hit markers** move: each hit snaps an X in round the crosshair from
  further out and fades -- bigger the more the hit did and for hits in a
  run, tilted a touch, white for a hit, gold a headshot, red (bigger,
  turning, lasting longer) a kill, green a heal. On a layer of their own, so
  they show aimed down the sights, through a scope and with the crosshair
  off. Colours, size and length are on the Crosshair page
  (`cl_crosshairHitColor`, `cl_crosshairHeadColor`, `cl_crosshairKillColor`,
  `cl_crosshairHitSize`, `cl_crosshairHitTime`).

The menu is `menu/Frame/Settings/menusettings`, built on `menu/MenuKit`.

**View bob.** Modern by default (`cl_bobStyle 1`, `Player/ViewBob`; the sums are
`GlacierModules/HeadBob`): the view goes as a head does on a body. It dips as
each foot of your own body comes down, whatever animation that plays, and goes
over the leg it stands on; walking it rolls from side to side, running it drops
sharply and sails; no two steps are quite alike. The eyes stay on what is ahead,
so the crosshair hardly moves. The weapon goes as in the first Modern Warfare: it
swings loosely after you in a wide, flat figure eight, dipping with each step, the
muzzle trailing the hands, and is carried lower and closer in the faster you move
(`CARRY` in `ViewBob`), up again as you stop. Turn and it comes late, and swings a
little past as you stop (`vm_lagDamp`). Down the sights all of that is gone, so they
stay on what you shoot at, whatever brought the gun up; what is left is a breath of
it, turned about your eye, and the shot's kick. Setting off leaves you behind for a moment,
stopping carries you on, and after a sprint you breathe quicker and deeper for a
while. On top of that the gun tucks aside in a sprint and leans into strafes, and
the view drops on landings. All of it eases, fades in the air, shrinks crouched,
and the view's is mostly gone down the sights. Settings -> Camera -> View bob (`cl_bob_amount`,
`cl_bob_camera_amount`, `cl_bob_movepose`, `cl_bob_sprintpose`, `cl_bob_tilt`, `cl_bob_idle`,
`cl_bob_rate`, `cl_bob_sync`; `cl_bobCamera 0` keeps the camera still). `cl_bobStyle 0` is
the Source viewmodel bob.

**Ragdolls.** Every body that dies -- a player, an NPC, a training dummy --
falls as a body, not an animation (`Player/Ragdoll`). As in Source, the
server says only what killed it; each client lays the body down from the
pose it was drawing at that moment. From there:
- **Joints:** each limb is on a ball joint at the shoulder, hip or neck,
  aimed along the limb with a human range (an arm swings forward and out,
  not back through the chest; a leg forward far more than back). R15 elbows
  and knees bend one way.
- **Arms go limp:** they start most of the way down from wherever they were
  (held out to aim, say), with a quarter of the other joints' friction and
  a small swing, so they fall with the body instead of ending up pointing
  straight off it.
- **Weight:** spread as a body's is: head 8%, trunk 50%, each arm 5%, each
  leg 16%.
- **Collision:** each limb has its own invisible collider (a Humanoid turns
  limbs' own collision off), so nothing sinks into the floor. Bodies collide
  with the world only: not players, NPCs, dropped weapons or cars, not each
  other, not their own limbs. Nor a window's unseen barrier (Zombies'
  windows; any part in the `GlacierWindow` collision group), so none hangs
  in the gap. Whoever has only gone limp (`ragdoll`) is stopped by that one.
- **Settling:** once every limb has been still for 0.6 s -- or 15 s after it
  fell, whatever it is doing -- a body is anchored where it lies. It costs
  nothing from then on. A round through a settled body wakes it.
- **Momentum:** it keeps the speed it was moving at.
- **The killing hit:** a shot moves the body by up to 4.5 studs/s, more for
  more damage, sized by the whole body's weight -- the struck limb takes a
  share at the point it was hit, the trunk the rest -- so a headshot jerks
  the head back without throwing the body over. A grenade throws the whole
  body away from the blast.
- **Bullets go through the dead:** a round passes straight through any dead
  body at no cost -- the ragdoll, and the body as it stood, which the
  server keeps hidden until it respawns. Rounds through a ragdoll still
  push it a little.
- **It falls over:** the legs give, so every body tips -- the way the blow
  sent it, or away from whoever killed it, or backward -- instead of
  folding straight down. The hips cannot bend far enough to sit upright,
  and there is only a touch of friction in the joints, never enough to hold
  a pose.
- **Gravity:** the game's (`sv_gravity`), not Roblox's, which is 2.7 times
  stronger: a body falls as a player does.
- **Head:** a round collider, so it rolls instead of standing on an edge.

**Dropped on death.** Whoever dies drops the gun they were holding, with
what was in it (`sv_dropOnDeath`): players, and NPCs too, unless a kind
says `dropWeapon = false`. `sv_dropAllOnDeath 1` drops every weapon they
carried, spread around the body. Walk over one of a kind you carry and its
rounds are yours, with the Scavenger ability or `sv_pickupAmmo all`
(docs/HUB.md). A melee weapon -- one whose `slot` is
`"melee"`, wherever it sits on the hotbar -- drops only with
`sv_dropMelee 1`.

Dead, your camera pulls back to watch your body fall before spectating
starts. In a Multiplayer match with respawns it is then whoever got you that
you see through, and in Search and Destroy your own side ([docs/MULTIPLAYER.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/MULTIPLAYER.md#dead)). Bodies fade after `avi_ragdoll_time` seconds (10), the oldest first past
`avi_ragdoll_max` (10). Settings -> Effects -> Bodies has these and
`avi_ragdoll_force`, `avi_ragdoll_friction` and `cl_deathcam`; `avi_ragdolls 0`
brings the death animation back.

**`ragdoll [seconds]`**, for fun: go limp and fall as you are, seen by
everyone. The camera follows your body (the mouse turns it), and you get up
on your feet where it lies after 4 seconds (`ragdoll 0`: until you say), on
Jump, or on `ragdoll` again. Shot dead while limp, the ragdoll is your corpse.
`avi_ragdoll_command 0` turns it off.

Limp is no way round fall damage. A body that stops hard -- a fall, a wall
at speed -- costs what a landing at that speed would (the speed it lost in
a sixth of a second, on `sv_falldamage_safe` / `_fatal`), except in water.
Getting up in mid-air carries the body's fall on, and on the ground keeps
half its slide; only a body lying on something is stood up on it.

**Ammo by class.** A gun's module says `ammoType = "ar"` (pistol, smg, ar,
shotgun, lmg, sniper, or a pack's own) and reloads from the player's pool of
that class, shared by every gun of it; ammo boxes (the **AmmoBox** tag) fill
it. A gun without `ammoType` keeps its own reserve. See docs/PACKS.md, Ammo.

**Behind the main menu** (F1, and the join screen) is the game itself,
blurred, with the camera circling slowly round you (`Player/MenuCam`). It
eases out from your eyes as the menu opens and back as it closes; your whole
body is drawn while it circles and the first-person weapon is kept out of
the shot. Dead, it circles where you fell: your body as it lies, then the
spot. Before you have ever spawned it circles a part tagged **MenuCamera**
(its `MenuRadius`, `MenuHeight`, `MenuSpeed`), else whoever you spectate,
else a spawn point. How far out depends on the room: it measures the walls
and ceiling round what it circles twice a second and goes most of the way
to the walls, close in a small room and up to `cl_menu_cinematic_dist` (35
studs) in the open, lower under a low ceiling. Settings → Camera → Behind
this menu, or `cl_menu_cinematic`, `cl_menu_cinematic_speed`,
`cl_menu_cinematic_dist` and `cl_menu_blur` (0 off). With both the circling and the blur off, the
old dark backdrop comes back so the words stay readable.

## Saves

Each player's settings, key binds, classes and career are kept between sessions, and packs
keep what they like per player and per world (Entropy Station keeps
everything a player carries and is, and every build). DataStore, one server
at a time, memory-only in Studio without API access. See
[docs/SAVES.md](docs/SAVES.md).

## Bullets

Bullets go through what is thin enough and glance off what they meet flat.
How far a bullet gets through depends on the weapon's `penetration` and the
material: a rifle goes through a plastic or plank wall but not a concrete
one. The flatter the angle, the likelier a ricochet, most of all off metal;
set a weapon's `ricochet` to tune it. Glass breaks and the bullet carries
on. The shooter sees the same path the server decides.

Rounds **fly** (`sv_ballistics`): they travel at the weapon's `bullet.speed`
and drop under gravity, still piercing and ricocheting, and the server
compensates for lag over the whole flight. They're drawn as a small sphere or
the weapon's own bullet model, with trails and tracer rounds. A weapon can
have a **scope** on alt fire: zoom levels, an overlay picture of its own (or
an iron sight with none), slower aim, tighter spread, scope animations, and
the crosshair hidden while in. Guns without a scope **aim down their
sights** (`sv_ads`, on as shipped; a weapon's `ads` says how, or `false` for
never): an `Aim` animation held on its last frame and played backwards
coming out, or, with none, the gun brought to the middle of the view by its
sight. The arms are frozen while aimed unless the gun has an `AimIdle` or
`AimWalk` animation. See [docs/BULLETS.md](docs/BULLETS.md).

## Sound

Sounds in the world reach you the way sound does (`Player/SoundSpace`):

- **They take time:** far sounds arrive late, at `snd_speed` (1125 studs a
  second): a shot 600 studs off is heard half a second after it.
- **Walls muffle them:** a ray from your ear counts the walls in the way;
  each makes it quieter and duller. Blocked, it looks for a way round --
  points near the sound, and near you, that see the other end (a door, a
  corner) -- and through one it is only a little muffled.
- **The room echoes:** rays from your ear, a few times a second, find how
  closed in you are and how big the space is; a reverb on everything you
  hear follows it, long in a hall and near dry outdoors.
- **Distant gunfire:** a gunshot (`fire_...` in any case, or `gunshot =
  true`; `gunshot = false` for one that is not, a knife's swing) carries
  past its range, fading slowly out to its `reach` (seven times its range,
  up to 5000 studs, or the def's `reach`), duller the further off -- or as
  its own `<key>_distant` sound (`distant = "<key>"` names another). With no
  distant sound, or one that will not load, it is the shot itself. Outdoors
  an echo follows, later the further off it was.
- A round's whiz, or its crack if it is faster than sound, is not delayed:
  it arrives with the round, before the shot that fired it.
- **Never from inside a part:** a sound placed inside something solid -- a
  door's at its middle, a turret's shot inside its box, an impact on the
  face it hit -- is moved just out of it first, by the nearest face (the one
  on your side, for a door), so that part is not a wall to it.
- **What is never in the way:** bodies and what they carry, NPCs, ragdolls,
  effects, drops, drones, turrets, the viewmodel, and any part you can
  neither see nor bump into (CanCollide off, Transparency 0.95 or more:
  regions, triggers, volumes) have `AudioCanCollide` turned off on each
  client, so Roblox's own acoustics do not muffle through them either. A
  wall or prop that should not block sound: turn its `AudioCanCollide` off.

Each can be turned off in Settings > Audio (`snd_delay`, `snd_raytrace`,
`snd_reverb`, `snd_distant`). Roblox's own acoustic simulation
(`snd_acousticSim`) stays off for world sounds while `snd_raytrace` is on.

Music (a mode's title songs, a map's hidden song) has its own slider,
Settings > Audio > Music (`snd_music`, 0 to 1), on top of the master volume.
Voices (a mode's spoken lines: the Zombies four) have theirs too, Settings >
Audio > Voices (`snd_voices`), and while one talks to you the rest of the
game's sound dips (Quieter under voices, `snd_voice_ducking`; to How quiet,
`snd_voice_duck`, 50%; `Sounds.Duck`, an `AudioFader` at the end of the
client's audio graph).

**Sounds that are in no place** (`GlacierModules/UiSound`), each a sound key, at
their own speed whatever slow motion does:

| Heard | Key | How loud (Settings > Audio) |
| --- | --- | --- |
| your round hits, or hits a head | `hitmarker`, `hitmarker_crit` | Hit sound |
| XP for a kill, points | `xp_gain` | Medals and rank ups |
| a medal (docs/MEDALS.md) | `medal` | Medals and rank ups |
| a rank up: a rank or a gun's level; an officer's rank or a gun's last level; the last rank or a prestige | `rankup_low`, `rankup_medium`, `rankup_high` | Medals and rank ups |
| a match won, Zombies' easter egg done | `victory` | Medals and rank ups |
| each of the last ten seconds of a match, or before one starts | `clock_low` | Medals and rank ups |
| a menu: a press, moving or hovering, going back, being told no | `ui_click`, `ui_move`, `ui_back`, `ui_error` | Menu sounds |
| a note coming up: one that asks something of you (an invite), one that only tells you something (deeper) | `ui_notify`, `ui_notify_low` | Menu sounds |

Every button in every menu, a pack's too, clicks by itself (`Player/MenuSounds`).
Give it, or anything it is in, the attribute `MenuSound` = "back" for the way
out, "error" for a no, or "none" for silence. From a script: `UiSound.Play("medal")`,
`UiSound.Menu("error")`, `UiSound.Notify("asks")` or `("tells")`,
`UiSound.Loop("my_hum", on, "mine")`, or for a countdown, every frame,
`UiSound.Tick("clock_low", secondsLeft, "mine")`: one tick as each of the last
ten comes up. A key says how many may be heard at once (`voices`), how soon again
(`gap`), how many seconds of it are played (`cut`) and which setting is its
volume (`by`).
How loud each is to begin with is its `volume` in `GlacierModules/SoundKeys`; a
player's own sliders for them (Settings > Audio > Feedback) go to 200%.

## Attachments and camos

Guns take attachments: optics, magazines (extended, fast), grips, stocks,
lasers and lights, and keychains (a picture on a swinging chain). They also
take camos: a picture or colour over the gun, still or moving (scrolling,
flipbook, rainbow, pulsing). **N** opens the gunsmith on the gun in your
hands; `attach`, `camo` and `attachments` do the same in the console. A gun
with them is a gun of its own (`ak47@RedDot+ExtendedMag#HexGrid`), so
damage, recoil, ammo, the viewmodel, everyone's view and drops all just work.
Packs add their own in `Attachments` and `Camos` folders. An attachment goes
only on the guns it was given a place on (Dev Tools' Gunsmith tab). The engine ships
no attachments, only a starter set of camos; those and the Zombies test map
are examples only their owner sees (`OnlyFor`, docs/PACKS.md). **Presets:** a player
sets up any gun once (the Zombies lobby's GUNSMITH) and gets it that way
whenever a game gives them that gun (`Glacier.KittedGun`); Zombies'
upgraded guns wear the Obsidian camo over it, its colour rolled each time. `sv_gunsmith`, `sv_attachments` and `sv_camos` let players change them
(Zombies closes the gunsmith in a match: guns come from your presets). See [docs/ATTACHMENTS.md](docs/ATTACHMENTS.md).

## Weapon levels

Guns earn XP from kills (more for the head) and go up levels. Levels unlock
attachments and camos for that gun: for every gun, or a gun's own ladder
over it. XP counts for the gun a gun was made from, so an upgraded AK
levels the AK. **It is kept for the whole game**, in each player's own save,
the same in every pack, mode and map. The rules are one module,
`ReplicatedStorage.GlacierModules.WeaponLevels`, which Dev Tools' Gunsmith tab (Levels)
edits. The HUD shows the held gun's level and XP. A banner says what a new
level unlocked, and the gunsmith dims what isn't unlocked yet.
`sv_weapon_xp`, `sv_weapon_xp_scale` (Zombies 0.5), `sv_weapon_unlocks`. See
[docs/WEAPON_LEVELS.md](docs/WEAPON_LEVELS.md).

## Credits and ranks

Kills, matches and rounds pay **credits** and XP, in every mode. Credits buy
weapons (each has a `price`, in its module or the balance sheet) and the
camos that have one; a bought camo is for every weapon, a camo without a price
is earned by a weapon's level, for that weapon. XP fills eleven **ranks**, and
a full last one can **prestige**, ten times. Each of the 121 has its emblem,
shown before the player's clan tag and name on the scoreboard, in chat and in
the lobbies. The main menu has the STORE and the BARRACKS (rank, clan tag,
record, account reset). `sv_career 0` turns it all off, `sv_career_unlocks 0`
only the prices. See [docs/CAREER.md](docs/CAREER.md).

## Explosions

`Glacier.Explode(position, opts)` (server; `Glacier1/Explosions`) sets one
off: its damage -- to players, NPCs, training dummies and breakable props,
the nearer the more (`(1 - d/r) ^ falloff`), less behind something solid
(`cover`, which only the world gives: bodies do not shield each other),
your own at `selfDamage`, and through body armour by `armorRatio` (small
0.6, medium 0.75, large 1: a rocket is not stopped by kevlar). The thrower
gets a hit marker when it hurt anyone else. And on every screen
(`Player/Explosions`):

- **the fireball:** an 8x8 flipbook played once, a second one turned behind
  it, sparks and bits thrown out and falling, and smoke rising after;
- **the flash:** a warm light that lights the room for a moment, with
  shadows;
- **scorch marks** on every surface the blast reaches -- the floor and the
  wall of a corner both, each smaller the further the blast was from it, kept
  on its face so none hangs off a ledge -- fading after half a minute. Only
  anchored parts and terrain take one. A scorch texture that will not load is
  left out and named in the output (a Decal's Texture wants an image id, not
  the Creator Store decal's id);
- **the bang:** `explosion_small`, `explosion` or `explosion_large` by its
  grade, carrying like a gunshot -- late by the distance, muffled through
  walls, distant far off;
- **felt:** the view shaken by how near it was, and close by, everything
  you hear muffled for a few seconds as it comes back.

Grades are `small` (radius 10, damage 55), `medium` (20, 98: a hand
grenade) and `large` (32, 160: a rocket, a barrel); a radius or damage given
overrides the grade's. Hand grenades go off through it, so do weapons whose
`projectile` has `explode` (docs/CLASSES.md), and the dev map's barrels.
Settings: Explosion shake, Deafened by blasts, Blast marks
(`cl_explosion_shake`, `cl_explosion_deafen`, `cl_explosion_scorch`).

## Water

Tag a part `Water` (or use Terrain water) and it is swimmable, Source-style:
you swim where you look, Space rises, Ctrl sinks, idle you drift down, and
Space + W at an edge hops you out. Waist-deep water takes a fall; with your
head under, the view goes blue and muffled and guns will not fire. What was in
it comes out dripping, beads of water over your arms and gun. NPCs
swim too: afloat with their heads out, at swim pace, climbing out at the
banks (a kind with `swims = false` keeps out). See
[docs/WATER.md](docs/WATER.md).

## Slow motion

`host_timescale 0.25` (a cheat) slows everything that plays:

- players, NPCs and grenades;
- every gameplay timer, from respawns and cooldowns to hunger;
- animations, particles, tracers, and Roblox's own physics (dropped guns,
  shards);
- the speed and pitch of every sound in the game, for as long as it plays.

`timescale 0.25 1` ramps there over a second. Menus, the console and the
network keep real time. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
(Time).

`host_timescale 0` is a **pause**: everything above stands still, what is in the
air hangs there, and all of it goes on from where it was.

With `sv_pause_all 1` the game pauses for you: when **every** player has the
pause menu up it slows down and stops, until any one of them resumes. Zombies
turns it on ([docs/ZOMBIES.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/ZOMBIES.md)); multiplayer leaves it off.

The big moments are slowed by themselves, and time comes back by itself:

- **Multiplayer:** the kill that wins the match, a match ending on the clock or
  on points, each Search and Destroy round's last kill or defuse, and the bomb
  going off. Who won is said as time comes back.
- **Zombies:** the round's last zombie, a Blast, and game over.
- **Gun Game:** the winning kill.

The picture drains, the view closes in a little, black bars come in for the
biggest, and a low hit sounds under it. `sv_slowmo 0` turns them off for the
server, `sv_zombies_last_slowmo 0` only the last zombie's and the Blast's.
**Settings > Slow motion look** (`cl_slowmo`) is how much is drawn on your own
screen. `slowmo final` (a cheat) plays one, to see it: `kill`, `big`, `finish`,
`blast`, `down` or `final`.

## Grenades

Press **G** (a controller's **R1**; `+grenade`) with anything in your hands: the
first grenade in your slots is swapped in, its pin comes out, and while you
keep holding it, it is held; let go and it is thrown, then what you had out
comes back. With a grenade already in your hands, the trigger does the same
and alt fire lobs it underhand (so does Aim held as G is let go). Drop moved
from G to **H**; a saved profile with G still on drop is moved over once.

A grenade is any item with `throwable = { ... }`. The engine's own is the
**dev nade** (`give dev_nade`; `ReplicatedStorage.GlacierContent.GlacierItems.dev_nade`, its
model the box `ReplicatedStorage.GlacierAssets.dev_nade`), for testing: each throw uses
one, and they stack 16 to a slot (`give dev_nade 16`). An item's `stack`
says how many one slot holds: a give or a pickup goes onto a stack of it you
already have before taking a slot of its own. The throw goes where you are
LOOKING, up and down included (the server takes your aim, as long as it is
the way your body faces):

```lua
throwable = {
	kind = "hegrenade",        -- the GrenadeDefs kind: its blast, bounce and sounds
	cook = true,               -- the fuse runs from the pin; held past it, it goes off in your hand
	fuse = 3.5,                -- seconds (from the pin when cooking, else from the throw)
	pullTime = 0.45,           -- the pin, without a Pull animation (its length with one)
	releaseMarker = "Release", -- the Throw/Lob animation's event where it leaves the hand
	releaseAt = 0.15,          -- seconds into the throw without that event
	speed = 80,                -- studs/s out of the hand
	keep = false,              -- true: never used up
	tactical = false,          -- true: counted as a tactical one on the HUD, not a lethal one
	-- and any GrenadeDefs number: lift, damage, radius, restitution...
},
stack = 16,                    -- how many one slot holds
viewmodelAnims = { Pull = ..., Hold = ... (looped), Throw = ..., Lob = ... },
```

**Pull** plays as the pin comes out, **Hold** loops while you keep holding
(cooking), **Throw** (or **Lob**) as you let go, and the grenade leaves at
its "Release" event. A cooking grenade shows its fuse in a bar under the
crosshair. Let it run out and it goes off in your hand; die holding a
cooked one and it drops live at your feet. Swap to anything else
(a slot key, the wheel, empty hands) before it leaves and the throw is
called off: the pin goes back in and the grenade stays. The server decides all
of it (`GrenadeServer`): the pin, what is left of the fuse, and the throw.

## Hotbar wheel

Hold **L1** on a controller (`+hotbarwheel`; any key can be bound to it):
your slots fan out round the middle of the screen, the look stick (or the
mouse, off a pad) points at one, and letting go takes it out. Letting go
without pointing at one (a tap of L1) puts your weapon away; tap again with
empty hands and the last one comes back. The view holds still while the
wheel is up. The controller's shoulders used to
cycle weapons; a profile still on that layout moves to R1 grenade, L1
wheel, with drop on the d-pad's down.

`mp_slots_toggle 1` makes the key of the slot you are holding put it away, and take it
up again, as Roblox's own backpack does (a mode's to set; Tycoon does).

## R15 bodies

Everything is R6. `avi_r15 1` puts an R15 body over everybody's in the world, playing the
same R6 animations live; your own arms, and what a round hits, stay R6.
Their feet stand on slopes and stairs as they are (`avi_footik`), whichever animation plays.
`avi_anims 1` lets players walk, run and jump as their own avatar does, and
`avi_spawneffects 1` plays their Roblox Plus spawn effect. All off by themselves, for a pack
to turn on: [docs/R15.md](docs/R15.md).

## Chat and scoreboard

**Chat** (Player/Chat) replaces Roblox's chat window: lines of white text
down the left, names in their team's colour, fading after `cl_chat_time`
seconds. **T** talks to everyone, **Y** to your team (`messagemode`,
`messagemode2`; `say` and `say_team` in the console). Roblox still carries
every message through TextChatService, so filtering, flood checks and
blocking work as they always did; only the drawing is Glacier's, and
nothing a player types is ever shown as rich text. `cl_chat 0` brings
Roblox's own window back for one player; `roblox_chat 1` (the server's) uses
Roblox's chat for everybody: its window, bubbles over the bodies, the game's own
lines in it, and Glacier's chat off by itself. It needs the place on TextChatService
(TextChatService > ChatVersion). The Rojo project sets that; a place still
on the legacy chat says so once in the console and leaves T quiet.

^ codes colour and animate the rest of a message:

| Code | Does | Code | Does |
|---|---|---|---|
| `^0`..`^9` | black, red, green, yellow, blue, cyan, pink, white, team colour, grey | `^R` | rainbow |
| `^W` | wave | `^S` | shake |
| `^P` | pulse | `^B` | blink |
| `^T` | types itself out | `^N` | back to plain |
| `^#rrggbb` | any colour, by its hex (`^#ff9640`) | | |

They stack (`^R^W` is a rainbow wave) until `^N`, and `^^` is a caret.
`sv_chat_codes` sets what everyone may use: 2 colours and effects, 1
colours only, 0 none. In chat, `/t <text>` goes to your team, `/mute` and
`/unmute <name>` hide someone for you, `/clear` empties it. Settings > HUD
> Chat has the rest. The server talks with `Glacier.ChatSystem(text,
[players])`: a grey line with codes, never for text a player typed.

**The scoreboard** (Player/Leaderboard, hold **Tab**) is one flat panel:
the map and mode on top, a ranked row for everyone, yours in gold, players
grouped under their team's colour band, spectators last, ping in colour.
HOST, the mod menu's VIP / ADMIN / CO-HOST, FRIEND, DEAD and MUTED show beside
names. Its columns are kills and deaths unless a mode picks its own:

```lua
Glacier.SetScoreColumns({
    { attr = "ZombiePoints", label = "POINTS" },
    { attr = "ZombieKills",  label = "KILLS" },
    { attr = "Deaths",       label = "DOWNS", low = true },
})
```

Each column is an attribute on every Player; rows sort by the first
(`low = true` sorts fewest first, `short = true` writes 12.5K for money), and `Glacier.SetScoreColumns(nil)` puts
the engine's back. A narrow copy is docked top right the rest of the time
(not in the main menu, nor on a phone); `cl_scoreboard 0` (Settings: Leaderboard in the
corner) turns it off. It has every column but those marked `wide = true`
(Multiplayer's assists). Both are as wide as what is in them, so names show
whole; on a small screen the corner's heads go to a letter (K, D) first,
and only then are long names drawn smaller.

**When a match is over** the big one comes up by itself: a mode's client
calls `Glacier.ShowScoreboard({ title = "VICTORY", color = ..., under =
"Score limit reached", right = "75 - 62" })`, and `ShowScoreboard(nil)` to
take it away. Multiplayer shows who won for four seconds, then this until
the next map.

**Bots get rows too**: `Glacier.ScoreBot(key, { DisplayName, Team,
NameColor, Dead, <your columns' attributes> })` lists something that is not
a player -- tagged **BOT**, ping **0**, its name in its own colour, under its
team -- and `Glacier.ScoreBot(key, nil)` takes it off. Zombies lists its
companion soldiers this way, with their points, kills and downs.

## Weapon lab

`wedit` (sv_cheats 1, an admin) opens the weapon lab for the weapon in your
hands, styled as the main menu, and closes it again. Under the weapon's
name, its damage a second, time to kill 100 HP, magazine and dump time,
and what it fires, worked out as you change it. Three pages:

- **Mods:** one click each, again to turn it off: Laser Beam, Minigun,
  Shotgun Everything, One Tap, Railgun, Rocket Launcher, Grenade Launcher,
  Explosive Rounds, Moon Bullets, Banana Arc, Pinball, Bottomless Mag
  (the magazine never runs dry: no round spent, no reload -- nothing else
  changes), Upgrade (Pack-a-Punch),
  Speed Demon, Kicks Like a Mule, Scope It, and Chaos (every number rolled
  at random; press again to reroll). A mod is worked out from what the
  weapon shipped with, so it is the same however often it is turned on,
  and shows ON while the weapon still has its values. One that does not
  fit (a knife has no accuracy to perfect) says so.
- **Tune:** sliders and switches for the numbers that matter, grouped:
  damage, firing, accuracy and recoil, bullet flight, the hitscan beam,
  the projectile and its blast, run speed. Drag or type; ↺ puts a field
  back. Hovering a row says what it does at the foot of the panel.
- **All fields:** every number, switch and word on the weapon, searchable.

A field the weapon does not have can be ADDED -- a rifle given a
projectile, a pistol given pellets -- and putting it back takes it away
again, with any table made to hold it (`WeaponTuning.SCHEMA`, `MODS`).

Changes go through the server to everyone, NPCs holding the same weapon
included, and are gone when the server stops: **Copy as Lua** shows them
ready to paste into the module (and prints them). Console: `wedit_set
damage 40`, `wedit_reset [field]`, `wedit_mod rocket [on|off]`,
`wedit_mods`, `wedit_export`.

## Mod menu

A menu in the style of the old console mod menus: a box on the right
(left, or in the middle) with a banner in the menu's colour carrying its
name, the page's name and where you are on it (3/14) under that, the
options on a see-through black shader with a solid bar behind the one you
are on, ON/OFF beside the toggles, a thin coloured outline, and it grows
and shrinks to fit the page. The controls run along the bottom of the
screen while it is open, what it did is printed bottom left, and "Welcome ... Status:
... Press ... for the menu" when you spawn. It is a cheat: the server needs
**`sv_cheats 1`** and **`sv_modmenu 1`** -- except for a developer
(`OnlyFor.DEVELOPERS`), whose menu is always on, at Host level, with
everything in it working whatever those two are set to.

- **Open and close:** hold **Aim** and press **Melee** (right mouse + V;
  L2 + R3), as those menus opened with aim + knife. The press doesn't also
  swing. `cl_modmenu_combo` (or Settings > Developer > Mod menu) picks Aim
  + Inspect, Crouch + Inspect or Aim + Use instead; `modmenu` opens it from
  the console or a bind.
- **Move about with the game's own buttons**, as those menus had it: **aim**
  scrolls up, **fire** scrolls down (hold either to keep going), **use**
  (E; Square / X on a controller) picks, **melee** (V; R3) goes back, and on
  the first page closes it. The arrow keys work too (Right / Enter picks,
  Left / Backspace goes back). Nothing is taken from the game while it is
  open: aiming still aims, firing fires, melee swings, jump jumps -- you can
  be seen jumping and knifing while you go through it.
  A choice (game speed, colour, side, combo) is a submenu with an entry for
  each value, the one in use marked ●.

**The host and verification.** Every session has a **host**
(`Glacier.Host()`, `Glacier.IsHost(plr)`; workspace's `GlacierHost`): the
private server's owner when they are here, else the admin who has been
here longest, else -- in Studio, or with `sv_host_public 1` (Entropy
Station turns it on) -- the first player in; when the host leaves, the
next takes over. The host is always an admin (see [Admins](#admins)). The
menu opens only for players the host (or a Co-Host) has **verified**, at a
level that decides what they get:

| Level | Gets |
|---|---|
| Verified | Main Mods, Multiplayer Mods, Weapons, Bullets, Aimbot, Visuals, Teleport -- all on themselves |
| VIP | + Fun Menu (spawning models, sounds), a pack's page (Zombies Mods) |
| Admin | + Players and All Players, Lobby / Host (game modes, bots) (a listed admin starts here) |
| Co-Host | + verifying people up to Admin, kicking, Anti-Join |
| Host | everything: making Co-Hosts or a new host, locking the menu for others |

Everything the menu does goes through the server (`ModMenuServer`), which
checks the level and runs it on the player's behalf, so a verified player
needs no admin rights; nobody can do anything to someone at or above their
own level. `host` lists everyone's level; `menu_access <player> <0-4>` sets
one from the console.

**The pages**, in order:

| Page | In it |
|---|---|
| Main Mods | God Mode, Demi-God, Infinite Ammo, Unlimited Reserve (the mag still empties, but reloads never use up what you carry), Infinite Equipment, No Clip, UFO Mode (hold the grenade key -- G, R1 -- to fly the way you look while it cooks a grenade; let go and you drop as it is thrown), Invisibility (NPCs ignore you, players cannot see you), Third Person, Speed x1/x2/x5/x10, Super Jump, No Recoil, No Spread, **Rapid Fire** (four times the rate and at least 900 a minute: no pump, no bolt, no charge), **Full Auto** (any gun fires while held, at its own rate), **Super Rapid Fire** (2400), **Auto Reload** (empty, the reload starts by itself, four times as fast), **Auto Drop Shot** (firing drops you prone), Clone Yourself, Dead Clone, Save / Load Position, Gravity (normal, low, moon, zero, heavy), Unlimited Stamina, Auto Revive (back where you fell), Show Coordinates, Show FPS, Flashlight, Heal, Ragdoll, Respawn, Suicide |
| A pack's page | each installed pack can add one (its `Commands` module, docs/PACKS.md), right after Main Mods: **Zombies Mods** (points, perks, power-ups, round editor, zombie options, the Mystery Crate, map options, revive / down: docs/ZOMBIES.md) and **Entropy Station** (materials, food, medical, clear builds) |
| Multiplayer Mods | Trickshot Options (Trickshot Aimbot: only with your feet off the ground; Platform Spawner under you; Visible Check; bots to your crosshair), Stats / Weapon Levels (max the gun you hold, max every gun -- everything they unlock unlocked --, reset one or all: `weapon_xp_max`, `weapon_xp_reset`) |
| Weapons | every class straight on the page (rifles, SMGs, LMGs, shotguns, launchers...): picking one **swaps the gun in your hands** for it (with your gunsmith preset), Specials / Wonder Weapons, Upgraded Weapons (any gun, given upgraded), **Camos** and **Attachments** for the gun in your hands (each slot, None or what fits; on at once, past the mode's rules and the gun's level, only what is yours by OnlyFor), **Drop Current Weapon** (even where the mode turns dropping off), Take All, Random Weapon, Give All, Give Item, Equipment (grenades; dev nades x16), Pack-a-Punch Current Weapon, Upgrade All, Death Machine, every weapon lab mod, Refill Ammo, the Weapon Lab. The empty-hands placeholder "Non" and any module with `hidden = true` are never listed or rolled |
| Bullets / Projectiles | what your shots do where they land: Explosive, Rocket, Nuke, Molotov (a fire that burns), Lightning (chains to four nearby), Magic (finds the nearest), Teleport Gun, Delete Gun (only what the menu spawned, and NPCs), Spawn Object Gun (any pack prop, or a basic shape), Gravity Gun, NPC Spawn Gun, **Earthquake Gun** (the ground shakes for everyone near where it lands) |
| Aimbot | Aimbot (while you aim, snaps to the nearest enemy you can see; never a teammate, bots included), Unfair Aimbot (any enemy, anywhere, aiming or not), Aim Target (head, chest, feet), Required ADS, Auto Shoot, **Visible Check** (off: the aimbot locks through walls too), **Trickshot Aimbot** |
| Visuals | Visions (Thermal, Night Vision, Black & White, tints, Low Visibility Fog, Rainbow, Disco Fog, Cartoon, Chrome), FOV Slider, ESP / Wallhack, ESP Boxes, ESP Names (everybody's, bots and NPCs too, drawn as names over heads are: your side in blue, the rest in red; health and distance under each), **Hide HUD**, Pro Mod (no bob or sway), Text Spawner (typewriter text, a line printed to everyone, a flashing message, a scrolling ticker -- presets or your own words, filtered) |
| Fun | Game Speed, Jetpack (hold jump), Human Torch, Disco, Earthquake, Rain Explosions, and at your crosshair: grenade rain, artillery, napalm, a kamikaze plane, a nuke, an NPC strike, fireworks, a blood fountain, **a care package** (a crate falls, a gun on it); spinning models, Stairway to Heaven, Skybase, Bunker, Sky Text, Spawn NPC, Ride a Vehicle, **AI Ignores You** for 30 seconds, the Model Menu (your look; any pack prop or a basic shape at your crosshair; delete all spawned) and the Sounds Menu (any sound key for everyone) |
| Teleport | to your crosshair, to the sky, save and load a position, to a player, everyone to you, the map's spawn points, its middle, above it |
| Lobby / Host | gravity, timescale, jump and speed for everyone, Anti-Join, Lock Menu for Others, Pause, Fast Restart, Restart Map, End Game, Change Map, Lighting, **Change Gamemode**, **Bots** (spawn, kick all, freeze, to your crosshair, AI ignores all players, show AI routes), clear drops and spawned models, respawn everyone |
| Players | **All Players** first (god, infinite ammo, verify / VIP / unverify everyone, kill, freeze, everyone to you or the sky, heal, respawn, blow up, take weapons, AI ignores all players, kick all), then everyone, **you first**: verification, give god / demi-god / infinite ammo / unlimited reserve / aimbot / all weapons / a weapon (swapped into their hands), teleport to me / to them, freeze, blind, send to sky, heal, respawn, kill, blow up, **drop their weapon**, take weapons, make invisible, **AI ignores them** (no NPC targets them, even one already chasing them), spawn an NPC on them, print their info, kick, make host |
| DATA | **the experience's developers only** (`OnlyFor.DEVELOPERS`; nobody else is shown it, and the server refuses anybody else): what is saved for a player, changed for good. You, everyone here, or anyone by name or user id, wherever they are: rank, prestige, XP, credits, Essence, cards, weapons, camos, weapon levels, clan tag ([docs/SAVES.md](docs/SAVES.md), Changing someone's save) |
| Menu Settings | theme, scrollbar / background / title / text colour, position (left, center, right), see-through, animations, **Scroll Speed**, Toggle Instructions, **Freeze Controls When Open** (you stand where you are; you still look, aim and fire), Sound On/Off, Default Binds (the combo), reset |

What the mods are is a set of player attributes only the server sets
(`ReplicatedStorage.GlacierModules.PlayerMods`), read the same way by the shot on your
screen and the server's check, so No Recoil, No Spread and Rapid Fire never
disagree with it.

**The stuck Trench Gun**, World at War's: any of Rapid Fire, Full Auto and
Super Rapid Fire on together with Infinite Ammo (or a Bullets mode and Auto
Reload) sticks a pump gun at its first shot. It fires by itself whenever it
is in hand, waits while another gun is out, and does not stop when the
options go off. On again, one shot, and off stops it; so does losing or
upgrading the gun, or going down. The rules: `GlacierModules/RapidFire`.
Everything spawned goes in `workspace.ModMenuBuilds`.
Left out, as Glacier has no such thing: killstreaks and Forge Mode.

## Admins

An admin's console commands reach the server (anyone else's are refused).
Three ways to be one:

- **The host**, from the moment they host -- nothing to type.
- **Made one by the host**: `admin <name>` (the closest name: user or
  display name, typed short; two equally close is refused). Kept in the
  host's world save (section `admins`), so on that world they are an admin
  from the moment they join, every time. `unadmin <name>` undoes it, for
  someone here or by the name they were saved under.
- **The developers** in `init.server.luau`'s `ADMIN_USER_IDS`, on every
  world -- who type `admin` each session to turn it on.

`unadmin` alone turns your own powers off for the session, `admin` back on.
Only the host and the developers make and unmake admins, so nobody climbs
past the host. `admins` lists who is one, here and saved. An admin carries
an `Admin` attribute (the scoreboard's ADMIN tag); in code,
`Glacier.IsAdmin(plr)` on either side, and on the server
`Glacier.MakeAdmin(plr)`, `Glacier.RemoveAdmin(plr or id)`,
`Glacier.SavedAdmins()`, `Glacier.CanMakeAdmins(plr)`.

**A pack's own page in the main menu**: `Glacier.AddMenuButton(text,
onClick, order)` (client) puts a button under Options, styled like the
engine's, with Quit moved down; `Glacier.MenuOpen()` says whether the menu
is up. Entropy Station's is its [station page](https://github.com/HuzzySnuzzy/Glacier-Entropy-Station/blob/main/docs/ENTROPY_STATION.md).

**A weapon made from another** (server): `Glacier.DeriveWeapon(base, class,
changes)` copies `base`'s module as `class` and changes its numbers as it
loads, on the server and every client alike. Use `scale = { damage = 2 }`
to multiply, `set = { isAuto = true }` to set, and `name` for its name. It
looks and sounds like `base`. Zombies' Upgrader makes its guns this way
(ItemRegistry.Derive).

**A pack's own screen in place of the main menu**: `Glacier.CoverMenu(owner,
on)` (client) keeps the menu holding the input but shows none of it, and F1
leaves it alone. `Glacier.OpenSettings()` opens Options over your screen, and
`Glacier.SettingsOpen()` says whether it is up. The Zombies lobby uses all
three ([docs/ZOMBIES.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/ZOMBIES.md)).

## Console names

Any command that takes the name of something -- a map, a pack, an item or
weapon, a game mode, an NPC kind, a vehicle, a grenade, a team, a lighting
preset, a cvar -- takes it SHORT: `pack_load entropy`, `loadmap out`,
`give ak`, `npc_create sol 3`. It resolves to the nearest name, in this
order: exactly, then one that starts with what you typed, then one that
contains it, then one with its letters in order; the shortest wins a tie.
Player names work the same way, except that two players equally near is an
error rather than a guess (`Config.Match`, `Config.ResolvePlayer`).

## Mouse side buttons

`mouse4` and `mouse5` bind like any key (Settings > Controls, or `bind
mouse4 +melee`), if Roblox passes the buttons on at all. That depends on
the engine version, the mouse and its driver. `input_watch` prints every
press for ten seconds, with what Roblox reports and the name it binds as.
A button that prints nothing never reaches the game; map it to a keyboard
key in the mouse's own software (G Hub, Synapse, ...) and bind that key.
`input_why mouse4` says what a key is bound to and why it would or would
not fire.

## Controllers

Gamepads work out of the box: sticks, a console-style default layout,
rumble, menu navigation, and aim assist for controller players only. Layout,
settings and how the aim assist behaves are in
[docs/CONTROLLER.md](docs/CONTROLLER.md).

Phones and tablets get the engine's own touch controls: a stick where your
left thumb lands (push past its ring to sprint), drag to look, a big fire
button you can look from, aim, crouch (hold for prone), jump, reload,
grenade, melee, and use when there is something to use. Tap a gun at the
bottom to swap, and the dial's keys for what a controller has on its d-pad.
Everything keeps clear of a notch or Dynamic Island, and the whole HUD has a
layout of its own there. See [docs/MOBILE.md](docs/MOBILE.md).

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

**Every map can have its own Roblox terrain.** Roblox has one Terrain, so a
map carries a copy of its own: a `TerrainRegion` called `MapTerrain` inside
it, with its water and material colours (ReplicatedStorage/GlacierModules/MapTerrain). When
a map loads, the server clears the Terrain and puts the map's down; loading
a map without terrain, or `clearmap`, puts back the place's own (what was
there at boot). In Dev Tools > Maps, opening a map sets the place's terrain
aside and puts the map's down (none yet: an empty one to sculpt with
Studio's Terrain Editor); Close and Export keep what you sculpted in the
map, and Close puts the place's terrain back. The open map's row says how
much terrain it has, with **Use the place's** (take the place's terrain for
this map) and **Clear terrain**. Play with a map open plays its terrain.

You cannot fall through it. Roblox's box queries never report terrain, so the
movement asks about it on its own (`GlacierModules/TerrainHull`): anything that
puts you into the ground puts you back on top, and a spawn or teleport onto
terrain your client has not been sent yet holds you there until it arrives.

Maps go in `src/ReplicatedStorage/Maps/`, one `.rbxm` per map, named as
`loadmap` should find it. `Dev_Baseplate` is built in (it is a
`.model.json` in that folder) and is what the server loads at boot until
`mp_startmap` says otherwise: a floor, four `spawn_any` spawns, and stairs, a
ramp, a surf ramp, boxes and a wall to test movement against -- and, west of
the spawns (`PropsDemo`), destructible walls and an explosive barrel to
shoot, and a light switch, a door, a med station, a repair console and an
armory button (one of every weapon, dropped on the floor) to press E on, each
with its Behavior module to read (docs/PROPS.md) -- and, east of the spawns
(`WaterDemo`), a pool to swim in (docs/WATER.md) -- and, past the range
(`Arena`), a walled yard where soldiers and zeds fight without end once a
switch on the stand lowers the wall between them, watched from a stand (Entropy Station's kinds: `pack_load entropy` first;
docs/NPC.md, The arena) -- and, east of the spawns past the pool:
`MaterialPads`, a labelled floor of every material to walk across and hear
its footsteps (SoundKeys.MaterialSteps; the last row is Roblox's newer
materials, which walk on the default track), and `AudioLab`, rooms to hear
Roblox's acoustic simulation in (`snd_acousticSim`): the Long Hallway (80
studs of concrete), the Great Hall (60 by 48, 30 tall, marble floor), the
Tiled Room off its east door, the Padded Room (fabric and carpet) off its
west door, the Metal Tunnel south of it (a dead end), and the Alley, two
36-stud brick walls open to the sky. Each has a region name; walk, talk and
shoot in each -- and, south of the spawns (`CarSpawner`), a pad with a
button that puts a `Car` (ReplicatedStorage.Vehicles) on it; pressed
again, it takes its last car away and gives a fresh one -- and further south,
`MoversDemo` and `WorldDemo` (lifts, doors, locks, triggers, gravity, air;
docs/MOVERS.md) and `PowerDemo`, rooms on power grids with a breaker,
generators, a powered door and lift and a laser fence (docs/POWER.md).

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
Where Lua 5.1 is installed it also runs `tools/test_plugin_code.lua`: Dev
Tools' code helpers against this repo's engine and packs -- that they still
read the engine's names, that every snippet compiles, and that no pack uses
a facade function, signal, sound key, cvar or hook the engine does not have.
The other `tools/test_*.lua` files (bullet paths, the weapon lab, chat's ^
codes) run beside it.
CI runs it on every push.

## Place settings

`default.project.json` sets the ones the engine depends on:

- `Lighting` -- Future lighting, an Atmosphere, Sky, bloom, colour
  correction and sun rays (see [Lighting](#lighting)); and
  `MaterialService.Use2022Materials`.
- `Workspace.StreamingEnabled = false` -- movement and vehicles are simulated
  on the client against the map geometry. With streaming on, geometry outside
  the streaming radius is not on the client, and players fall through it.
