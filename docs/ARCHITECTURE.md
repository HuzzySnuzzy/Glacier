# How Glacier fits together

Two VMs, five layers. Shared definitions at the bottom; server systems and the
client controller above them, each in its own VM; two rendezvous points that
let systems find each other without knowing load order; GUIs on top.

```
            SERVER VM                                 CLIENT VM
  ┌───────────────────────────────┐       ┌───────────────────────────────┐
  │ Gamemodes: Custom, GunGame    │       │ Console · menu · fx (GUIs)    │
  ├───────────────────────────────┤       ├───────────────────────────────┤
  │ Glacier (facade) · Registry   │       │ Glacier.ClientFolder()        │
  ├───────────────────────────────┤  net  ├───────────────────────────────┤
  │ Glacier1 + server systems     │◄─────►│ Player controller + modules   │
  ├───────────────────────────────┴───────┴───────────────────────────────┤
  │ ReplicatedStorage: Config, ItemRegistry, *Defs  (+ content from packs) │
  └───────────────────────────────────────────────────────────────────────┘
```

## Shared: `src/ReplicatedStorage`

Pure data and rules, required by both VMs.

| Module         | What it is |
|----------------|------------|
| `Glacier`      | The front door. Lazily resolves any engine module or server API by name (`G.Physics`, `G.Respawn(plr)`), errors when asked for something from the wrong VM. Gamemodes and tools should only ever need this. |
| `Config`       | Every cvar (`Define`) and console command (`Command`). Flags decide who may change a value and whether it replicates. |
| `ItemRegistry` | Name → definition for everything you can hold. Modules in `ReplicatedStorage.Weapons` and `.Items`, which packs fill at boot (and later: the folders are watched); world models are Models named by class at the ReplicatedStorage root. `WeaponRegistry` forwards here. |
| `Inventory`    | Slots as items, not strings. Shared so the client predicts what the server decides. Up to ten slots (keys 1-9, 0); `mp_slots` is how many are in play (default 4) and `mp_slotrules` whether each weapon keeps to its named slot (`strict`, CS) or anything goes anywhere as a stack (`free`). |
| `VehicleDefs`, `GrenadeDefs`, `Recoil`, `AnimDefs`, `SoundKeys`, `WeaponTuning`, `AssetId` | Definitions and pure functions for their systems. |
| `AirRoute` | A way through the air round what is in it, for anything that flies: climb out, straight across if it is open, else a search (A*), in by a door if need be; and flying it, corners rounded. The Tycoon's drones use it; so can a pack (`G.Await("AirRoute")`). |
| `GameClock` | Game time: real time times `host_timescale`, added up each frame, on each side. Every gameplay timer counts in it (see Time, below). |
| `NPCKindFields`, `NPCLook` | What an NPC kind's settings can change (read by NPCServer and Dev Tools' NPCs tab), and a look turned into a HumanoidDescription (NPCServer dresses NPCs with it; the tab's Preview builds the same). |
| `BulletPath` | Where a bullet goes after it meets something: through it (penetration), off it (ricochet, rolled from the shot's seed) or no further. Run by WeaponServer to decide and by the shooter's client to draw the same path. See docs/BULLETS.md. |

## Server: `src/ServerScriptService/Glacier1`

**Boot.** `init.server.luau` runs first in its own script and:

1. creates the core remotes (config sync, console, puppet/animation relay,
   weapon equip, sound relay);
2. owns admin: `ADMIN_USER_IDS` is who MAY elevate, `admin` elevates, and
   `Registry.IsAdmin` is the one rule every other system asks;
3. installs the client: every second it makes sure each player's PlayerGui
   holds a copy of `Player`, `Console`, `menu` and `fx`, cloning any that are
   missing. (So a ScreenGui that resets on spawn comes back a second later and
   its scripts run again -- GUIs must find-or-reuse what they create.)

**No Roblox characters.** `Players.CharacterAutoLoads` is off (set in
`default.project.json`): bodies are Glacier's own `RawBody` + `Puppet`.
Loading a character -- autoload, or a gamemode calling `LoadCharacter` --
resets PlayerGui, which deletes the client controller; it is reinstalled a
second later and every module starts over.

**Systems.** Every `*.server.luau` beside it is one system and starts at the
same moment as the rest, in no guaranteed order. They meet through:

- **Remotes**, published by their owner with `Glacier.EnsureRemote(name)` and
  waited for by everyone else with `Glacier.Remote(name)`.
- **`Registry`**, a ModuleScript returning one shared table. A system
  publishes its API there; others poll for it.

| Registry key      | Published by            | What it is |
|-------------------|-------------------------|------------|
| `Lifecycle`       | PlayerLifecycleServer   | Spawn, respawn, unload, kill, loadouts. Bodies are `workspace.<UserId>RawBody` with a `Puppet` (an `R6Rig` clone). |
| `WeaponServer`    | WeaponServer            | Lag-compensated hitscan. Players are rewound from a 1s history; anything else with a Humanoid is hit by a plain world ray. |
| `ItemServer`      | ItemServer              | What using an item does (`server.OnUse`). |
| `Grenades`        | GrenadeServer           | Authoritative projectile sim. |
| `Vehicles`        | VehicleServer           | Spawning and seats. Driving is simulated on the client. |
| `Gamemode`        | GamemodeServer          | What mode is running, for the debug HUD. |
| `IsAdmin`         | Glacier1                | The admin rule. |
| `Hub`             | HubServer               | The match this server plays, if the hub made it ([HUB.md](HUB.md)). `HubRole` says what the server is, before anything loads. |
| `Loadouts`        | LoadoutServer           | Players' classes: `Give`, `Resolve`, `Pick`. |
| `Career`          | CareerServer            | Credits, ranks and what players own: `Earn`, `Buy`, `Owns`, `Reset` ([CAREER.md](CAREER.md)). `Change` (on `Cards` and `WeaponXP` too) is DataServer's, for the mod menu's DATA page. |
| `Packs`           | PackServer              | What is installed (`Installed`), `Load(assetId)`, and `Ready` once every listed pack has been tried. |

`Health` is a ModuleScript, not a system: CS 1.6 hitgroups and armour on
**any Humanoid model**, with state in attributes so HUDs read it for free.
**Damage by limb** (ReplicatedStorage.GlacierModules.LimbDamage): a weapon's own
`limbDamage = { Head, Torso, LeftArm, RightArm, LeftLeg, RightLeg }`,
times its damage, for a hit on that part of an R6 body; a limb it leaves
out takes its class's default (its `ammoType`: pistol, ar, smg, lmg,
shotgun, sniper; melee for a melee weapon; or `limbClass`), and with no
class, Counter-Strike's (head 4, legs 0.75). Class defaults: head 4 for
pistols, rifles and snipers (whose torso is 1.25), 3 for SMGs and LMGs, 2
for shotguns. A body's `HitMult_<group>` (a game mode's: Zombies' legs) is
over the class's default, never over the weapon's own. Dev Tools' Weapons
tab edits it (Damage by limb), each box showing the class's in grey.

**+use on tagged things.** Anything tagged `GlacierUse` gets a prompt
(Player/Interact). Use is **held**: the key down for `cl_use_hold` seconds
(0.2; a thing's own `UseHold` attribute wins, and `UseRepeat` uses it again
every so often while still held), a bar filling under the prompt. Interact
picks what you look at by a ray down the aim first (what the crosshair is
actually on), then by a cylinder around it, nearer and more central
winning. Using one sends it to `UseServer`, which checks
it is real, in the world, and in reach of a living player, then fires
`Glacier.On("Used", fn(player, instance))`. The engine gives it no meaning;
whoever listens does.

**Content.** `PackServer` installs packs ([PACKS.md](PACKS.md)): the ones in
`ServerStorage.Packs` as the server boots, then the asset IDs in `PackList`
over the network. Their modules go to `ReplicatedStorage.Weapons` / `.Items`,
their models to the ReplicatedStorage root, their maps to `Maps`, their
vehicles to `Vehicles` (where the attributes on each model are its tuning), and
their systems to `PackSystems` -- code the engine starts deliberately, the
server half once every pack is in and the client half on every client -- and
their NPC kind settings to `ServerStorage.NPCKinds`, which NPCServer lays over
each kind's definition at spawn (`NPCKindFields`, `NPCLook`). A pack's
`AutoLoad` attribute overrides its PackInfo's `Enabled`; a local copy of a
PackList asset (`SourceAssetId`) that installs stands in for that asset. Apart
from that the engine does not know a pack exists; it only sees content arrive.

**Gamemodes.** `GamemodeServer` boots the module named by `mp_gamemode` from
`Glacier1/Gamemode/` once `Registry.Lifecycle` exists and `Registry.Packs`
is ready (or ~20s have passed) -- `Custom` unless a
script or the `gamemode` command says otherwise. (Not on the hub, which plays
nothing, nor on a match it made: HubServer starts that one.) A mode is a module returning
`{ Name, Start, Stop, Status? }`; Stop must undo everything Start connected,
because `gamemode X` stops one and starts the next in the same server. The
join screen, Resume and respawning belong to the mode: `Custom` is free play,
`GunGame` is the ladder with rounds.

## Client: `src/ServerScriptService/Glacier1/Player`

`Player` is a LocalScript cloned into PlayerGui; its children are the client.
`init.client.luau` requires them, calls each `Init`, pulls a config snapshot
(`ConfigSync:FireServer()`), then runs **one** RenderStepped in this order:

```
timescale → Spectate, ServerDebug, Interact, Grenades     (always: HUD-ish)
— stop here if there is no body —
Input.UpdateWishDir
Vehicle.Update            → if seated: Debug, Crosshair, Sounds; done
Physics.Update            fixed-step kinematic sim; publishes State.tickAlpha
Character → Weapons.PreRender → Visuals → Weapons.Update → Debug → Crosshair → Sounds
— then, whichever path the frame took —
Flares.Update             glare and lens flare, from wherever the camera ended up

PackSystems.Init (after every other Init) starts each pack system's client half.
```

Stepping before drawing is deliberate (see the comment above that loop).
Heartbeat sends the body's state to the server (`PuppetSync`), sixty times a
second at most; the server passes it on to the others thirty times.

### What nobody can see

Roblox itself does not draw what is off the screen, or hidden behind walls: we
add nothing to that. What it can't know of is the work our own code does for
each body and gun every frame, so that is put off when nobody can see it:

- **Where a body is** is set every frame, always. It is what shots, footsteps
  and rounds through walls go by.
- **How it holds itself** -- the aim of its arms and head, a crawl, its feet put
  on the floor -- every frame while it may be on the screen, ten times a second
  when it can't be, thirty when it is far off (`GlacierModules/BodyDetail`,
  `Player/InView`). Through a scope far off counts as near. Behind a wall counts
  as seen: finding out takes a ray for each, and a round may go through.
- **A moving camo** on someone else's gun, and **gear swinging** on a body, stop
  while they are off the screen.
- **An NPC's footsteps** are worked out only as far off as a step can be heard.

Anything new that does something for every body each frame should ask
`InView.Of` the same way.

**`State` is the blackboard.** Input writes intent, Physics and Vehicle write
motion, Weapons writes fire state, Visuals/Sounds/HUDs read. Modules talk
through State rather than to each other wherever they can.

**GUIs** (`Console/`, `menu/`, `fx/`) are LocalScripts in ScreenGuis. They
reach the client modules through `Glacier.ClientFolder()` -- never their own
search -- because a second copy of `Input` has different events and every key
wired through it would silently do nothing.

## Time

**Everything that plays follows `host_timescale`.** There are two clocks:

- **Game time.** Real time times the scale.
  - On a client it is `State.gameTime`: movement, animations, recoil, view
    bob, tracers, vehicles.
  - Everywhere else it is `ReplicatedStorage.GlacierModules.GameClock`: `Now()`, `Wait()`,
    `Delay()`, `Debris()`.
  - Gameplay timers count in it: NPCs (moves, thinking, reaction, melee,
    corpses), spawners, the server's fire-rate limit, recoil and reload,
    grenades (fuse and flight), prop, dummy and player respawns, use and
    item cooldowns, weapon drops, gamemode respawns, `mp_restartgame`,
    effect lifetimes, region fades and ambience, and a pack's own timers
    (Entropy's needs, breath, sickness, refills).
- **Real time** (`os.clock`, server time) is for what must not slow:
  - menus, the console and the HUD's own animations;
  - spam guards on what a client sends;
  - the network: lag compensation rewinds by server time, and interpolation
    buffers run on real time;
  - the ramp that moves the scale (`TimeScaleServer`).

Each side counts its own game time, so never compare a server game time
with a client's.

**Sound.** Its speed, and so its pitch, is times the scale, as in Source, all
the while it plays: one already ringing slows with everything else, and one
that began in slow motion is itself again after it. `Player/SoundClock` keeps
each sound's own speed and sets it again whenever the scale changes. This covers
the engine's one-shots and loops, footsteps, vehicles, region ambience, rain,
the heartbeat, and every `Sound` in the world, a map's or a pack's
(`Player/TimeScaleFX` finds those). Menus, the chat and HUD cues
(`PlayLocalSound`) keep real time.

- In the engine's client code, give a sound its speed with
  `SoundClock.Set(sound, speed)`, never `sound.PlaybackSpeed = speed`: the test
  (`tools/test_soundclock.lua`) looks for that.
- `Sounds.PlayAt(key, pos, pitch, volume, { real = true })` plays one at its own
  speed however slow the game is (the hit under a slowed moment).

**Roblox's physics** has no time scale, so it is given one.
`TimeScaleServer` sets gravity to the scale squared, and multiplies each
loose part's velocity by every change of the scale: the server's parts
there, a client's own shards, shells and ragdolls in `Player/TimeScaleFX`.
Anything given a speed is given it times `GameClock.Scale()`. A dropped gun then
falls, bounces and slides along the same path, slower. Particle emitters'
`TimeScale` follows it too.

**The big moments.** `Glacier.SlowMotion(kind)` on the server slows one down
and brings time back by itself, to whatever `host_timescale` was. The kinds,
how slow each is and for how long, are in `GlacierModules/SlowMotion`: `kill`,
`big`, `finish`, `blast`, `down`, `final`. A kind only cuts in on one of a lower
rank. It returns the real seconds until time starts to come back, which is when
to say who won, and until it is over; both 0 if it does not play
(`sv_slowmo 0`, or a bigger one is on). A second argument changes its numbers:
`Glacier.SlowMotion("kill", { scale = 0.5, hold = 0.4 })`.
`Glacier.SetTimescale(1, 0)` ends one. `ReplicatedStorage`'s
`GlacierSlowMotion` attribute says which is playing; `Player/SlowMotionFX`
draws what goes with it.

**The pause.** `host_timescale 0` stops the game. `GameClock.Scale()` is then a
ten-thousandth rather than nothing, since so much divides by it;
`GameClock.Paused()` says so. Roblox puts parts that hardly move to sleep, so
loose parts have their speed taken off them, and given back as time starts
again (`GameClock.Follow`).

`sv_pause_all` does it when every player has the pause menu up
(`GamePauseServer`; each screen says when its menu goes up, `Player/PauseSay`).
Everyone in the server counts, the dead and watching too, but not one still
loading in, and nothing pauses with nobody alive. Time eases down over 0.9
seconds and back over 0.7 (`Registry.TimeScale.Pause(true)` / `(false)`), to
whatever it was; no slow motion plays while it lasts. `ReplicatedStorage`'s
`GlacierPaused` and `GlacierPausers` ("1/3") say how it stands, and the pause
menu shows them. **A timer on real time runs on through a pause**: count
gameplay in game time, and use `GameClock.Shared()` for a moment the server and
the screens must agree on (a pose's start, a crate's roll).

**The safety.** It puts the scale back to 1 after 30 seconds, but only for
slow motion an effect started (the `SetTimescale` bindable) that never came
back. A value set by hand (`host_timescale 0.3`, `timescale`) stays.

## The network surface

| Owner                  | Remotes |
|------------------------|---------|
| Glacier1               | ConfigSync, ConsoleEvent, ConsoleLog, ConsoleBroadcast, PuppetSync (unreliable), AnimationSync, EquipWeaponEvent, SoundReceiver |
| PlayerLifecycleServer  | PlayerLifecycle, InventorySync, CreateBody, CreatePuppet |
| WeaponServer           | FireWeapon, BulletFX, RecoilSync, ReloadWeapon |
| WeaponDropServer       | DropWeapon, PickupWeapon |
| MapServer              | MapCleanFX: every screen clears its own ragdolls, blood, bullet holes, scorch marks, shells and shards (`Player/MapClean`) |
| ItemServer             | UseItem |
| GrenadeServer          | NadeEvent, Flashed (unreliable) |
| VehicleServer          | EnterVehicle, ExitVehicle, VehicleSync, VehicleState |
| FallDamageServer       | FallDamage |
| SoundRelayServer       | SoundFX (unreliable): one-shots as events, looping sounds as state with keepalives |
| UseServer              | UseTagged: +use on a `GlacierUse` thing, range-checked, then `Glacier.On("Used")` |
| ServerDebugServer      | ServerDebug (unreliable) |
| ConsoleManifestServer  | ConsoleManifest |
| VehicleTuneServer, WeaponTuneServer | VehicleTune, WeaponTune |
| Screenfx               | fx_Death |
| Player_Gametuner       | ShowJoinUI, RequestSpawn |
| GamePauseServer        | PauseSaid: a player's pause menu went up or down |
| HubServer              | GlacierHub: the main menu's asks (find, create, join, list, leave), and what it shows |
| `Glacier.Medal`        | GlacierMedal: a medal, to whoever won it; OnMedal (server only) |
| LoadoutServer          | GlacierClasses, ClassPicked (server only) |
| DataServer             | GlacierData: the mod menu's DATA page, developers only ([SAVES.md](SAVES.md), Changing someone's save) |
| CareerServer           | GlacierCareer: what the store and the barracks ask for, and a player's own career; OnPromoted, OnBought (server only) |

Server-to-server **bindables**, also in ReplicatedStorage:

- events, surfaced as `Glacier.On(name, fn)`: `OnPlayerKilled`,
  `OnPlayerSpawned`, `OnPlayerJoined`, `OnDamage`, `MapChanged`, `MapCleaned`
- calls, wrapped by Glacier verbs (`G.LoadMap`, `G.GetSpawnPoint`,
  `G.SetTimescale`, ...): `SetMap`, `GetMap`, `GetSpawnPoint`,
  `HasSpawnPoints`, `SetTimescale`
- loadout plumbing for gamemodes (Player_Gametuner): `setPlayerDefaultLoadout`,
  `setPlayerSpawnReq`, `setPlayerGGLevel`

## A map between two rounds

`Glacier.CleanMap()` on the server (or `cleanmap` in the console) puts the
map back as it was when it loaded, without loading it again. Loading it again
costs everyone a loading screen.

| | |
|---|---|
| gone | bodies, dropped guns, grenades and smoke, rockets in the air, blood, bullet holes, scorch marks, shells, shards |
| as they were | everything `Destructible` (whole, full health), doors and lifts (their end and their lock), ammo boxes, triggers with `TriggerOnce` |
| left alone | players and NPCs who are alive, what players built, vehicles, an ammo box with `AmmoOnce` that was taken |

A mode or a pack that keeps something of a round itself hears it done:
`Glacier.On("MapCleaned", function(map) end)`. The Multiplayer pack calls it
before every countdown. Going to another map sweeps up the same litter.

## Maps and the editor

A map is a Folder in `ReplicatedStorage.Maps` (a Model loads too, as older
maps are; Dev Tools makes Folders, so a click in Studio selects a part, not
the whole map); MapServer clones it into
Workspace (`loadmap`, or `mp_startmap` at boot). What a map's parts DO is
their CollectionService tags, read by the systems listed in
`ReplicatedStorage.GlacierModules.MapTags` -- and, for a pack's own tags, in that pack's
`MapTags` module. The Glacier Dev Tools plugin (`plugin/`) draws its Tag tab
and its checks from both.

The plugin edits a map by moving it into Workspace and setting the
`GlacierEditing` attribute (and `GlacierEditFrom`, where it goes back to).
MapServer looks for `GlacierEditing` at boot: a map left open is moved back
into Maps before anything loads, and in Studio it is the map that loads.

## Adding things

- **A weapon or item**: in a pack ([PACKS.md](PACKS.md)): a module in its
  `Weapons/` or `Items/` returning the table (copy
  `docs/examples/Base/Weapons/ak47.luau` or `docs/examples/Base/Items/Apple.luau`),
  with its Model inside the module.
- **A cvar or command**: `Config.Define` / `Config.Command` in the system that
  owns it. Flags: `REPLICATED` to sync to clients, `CHEAT` to gate behind
  `sv_cheats`.
- **A server system**: `Glacier1/Foo.server.luau`. Publish your remotes with
  `Glacier.EnsureRemote`, your API on `Registry.Foo`.
- **A map tag**: read it in your system, and add a line to
  `ReplicatedStorage.GlacierModules.MapTags` so the editor offers it (the checker fails if
  MapTags names a tag no script mentions).
- **A gamemode**: `Glacier1/Gamemode/Foo.luau` returning
  `{ Name, Start, Stop, Status? }`; `gamemode Foo` switches to it.

## Seams worth fixing next

Found while mapping all of the above. None is broken today; each is where the
engine is harder to extend than it needs to be.

1. **Server-only bindables live in ReplicatedStorage** (`OnPlayerKilled`,
   `OnDamage`, `ConfigSet`, `ConfigExec`, `setPlayer*`, ...). Clients can see
   them. They belong in ServerStorage, reached through Glacier.
2. **`ADMIN_USER_IDS` includes `-1`** (anyone in Studio solo play) and is
   hard-coded in `init.server.luau`.
3. **Hooks with no caller in this repo**: `Spawnplayer`, `Respawnplayer`,
   `ConfigSet`, `ConfigExec`, and the `WeaponRegistry` forwarder. Kept because
   the `Custom` gamemode in your Studio place may use them -- once it is in
   the repo, anything it does not use can go.
4. **Bodies are per-Player.** RawBody names, lag-compensation history and
   PuppetSync are keyed by `Player`. For NPCs, the hit and damage side already
   works (world ray + `Health` on any Humanoid); what is missing is an NPC
   body spawner, an AI brain, and NPC deaths reaching `Glacier.On("PlayerKilled")`
   or a sibling signal.
