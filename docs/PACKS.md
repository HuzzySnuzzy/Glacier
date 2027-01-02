# Content packs

Weapons, items, maps and shared models are not part of the engine. They come
in **packs**, which `PackServer` installs into the running game when the
server starts. A pack is one Model (or Folder) that carries everything a
piece of content needs: the definition module and the world model, side by
side.

**NPC behaviours:** a pack's `Behaviors/` folder holds ModuleScripts, one
kind's own mind each: what it does with the body the engine runs. They are
installed to `ServerStorage.NPCBehaviors` and never sent to players
(docs/NPC.md, Behaviours).

**The engine's modules** are in `ReplicatedStorage.GlacierModules` (Config,
ItemRegistry, Classes, SoundKeys...); only `ReplicatedStorage.Glacier`, the
front door, is at the top. Pack code that required one at the top
(`ReplicatedStorage.Config`) asks the folder now:
`require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))`.
Weapon and item modules that are plain tables need no change. Remotes are in
`ReplicatedStorage.GlacierRemotes`: make yours with `G.EnsureRemote(name)`
and find them with `G.Remote(name)` (both use the folder).

## Where packs come from

At boot, in this order:

1. **`ServerStorage.Packs`**: packs in the repo, `src/ServerStorage/Packs/`,
   in name order. The engine's starter content is one of these: `Base`.
2. **`Glacier1/PackList.luau`**: packs on Roblox, by asset ID, in list order.

And at any time from the console, as an elevated admin:

```
pack_load 1234567890       install a pack from Roblox now
pack_load Entropy_Station  install a repo pack that ships off, by name
pack_list                  every pack: installed (green, with what each brought)
                           and available but off (red)
```

**A repo pack can ship off.** `Enabled = false` in its PackInfo leaves it
out at boot; `pack_list` shows it as off and `pack_load <Name>` installs it,
systems and all, whenever you want it. The Entropy Station pack ships this way.
A pack's `AutoLoad` attribute, when it is set, decides instead (Dev Tools'
Packs tab: **Autoload**): `true` installs it at boot, `false` leaves it off.

**A pack can be a game.** `Gamemode = "Zombies"` in its PackInfo names the
mode it is played as. When the pack installs at Play, the engine starts that
mode instead of the default (Custom). It is the first such pack in install
order, and a place that set `mp_gamemode` itself keeps its own.
`mp_packmode 0`, or the pack's Autoload off, keeps Custom. The Zombies pack
ships this way. So does the Tycoon pack ([TYCOON.md](https://github.com/HuzzySnuzzy/Glacier-Tycoon/blob/main/docs/TYCOON.md)), which starts with
no menu at all, and has a menu of its own ([below](#the-main-menu-your-way)).

**A pack can be on the main menu.** `Hub` in its PackInfo lists its modes
under MULTIPLAYER or ZOMBIES, each played on servers of its own that install
the pack when they need it: official ones, and players' custom games
([HUB.md](HUB.md)). Such a pack stays off at Play: one with a `Gamemode`
ticked to load is what the place plays, and the hub is then off.

**Editing a pack from Roblox (Dev Tools: Load a pack).** Type its asset id,
or click **Insert** by an entry of PackList. A copy goes in
`ServerStorage.Packs` and can be edited with every tab: its maps on Maps, its
NPC kinds on NPCs, its modules on Packs. It is marked `SourceAssetId` (the
asset) and `AutoLoad = false`, so it does **not** install when Play starts
until you tick Autoload. With Autoload on, it installs **instead of** that
asset: PackServer skips the asset in PackList, so your edits are what plays.
With it off, the original loads from Roblox as before. A pack is code, so
insert only packs you trust.

**One of each pack.** A pack whose name is already installed is left out,
wherever it comes from, and the output says so: a copy in
`ServerStorage.Packs` with Autoload on stops PackList's copy of the same pack
loading over it even without its `SourceAssetId` (or with another), an
asset listed twice installs once, and a second local copy of a pack is left
out. `pack_load` says "already installed" for either.

Every pack goes through the same install, so a pack that works from the repo
works from an asset ID.

## What a pack may use

A pack can live anywhere: its own repository, an asset on Roblox. So that it
keeps working as Glacier changes, it uses what is **open to packs**, and nothing
else of the engine:

- **`Glacier.<name>`**: every function there, and every module in its list
  (`MODULES` in `ReplicatedStorage/Glacier`). `Glacier.ListNames()` says them all.
- **A shared module of that list** may be required by its name instead:
  `require(ReplicatedStorage.GlacierModules.ItemRegistry)` is `Glacier.ItemRegistry`.
- **Its own mode's module**, from its commands and items:
  `Glacier.ModeModule("Infection")` (server; nil when there is none).

`ServerScriptService.Glacier1`, and a module of `GlacierModules` that is not in the
list, can change any day. `tools/pack_api.py` says where a pack uses one
(`python tools/pack_api.py <the pack's folder>`), and `tools/check_place.py` runs it.
Missing something? Put it in the list, or ask for it.

**`Glacier = "1.2.0"` in PackInfo** is the oldest Glacier the pack works with. On an
older one, or one with another first number, it is not installed: the output, `pack_list`,
the main menu and Dev Tools say which it needs. `version` in the console says which
this one is (`GlacierModules/Version`). There, the last number goes up for what packs
cannot notice, the middle one when there is something new for them, and the first
when something they could use is gone.

**A later pack wins.** Anything already installed under the same name is
replaced, and the output says so in one line per pack ("X overrides 10 from
Base: ..."), so a pack that overrides another goes after it.

## What a pack looks like

```
RiflePack                (Model or Folder; the name is up to you)
  PackInfo               ModuleScript, optional: return { Name = "Rifles", Author = "you", Version = "1",
                           Glacier = "1.2.0", -- the oldest Glacier it works with ("What a pack may use")
                           Enabled = false, -- only for a repo pack that should wait for pack_load
                           Gamemode = "Zombies", -- optional: the mode it is played as, started at boot
                           Hub = { Game = "rifles", Title = "RIFLES", Modes = { ... } } -- optional: a game on the main menu (HUB.md) }
  Weapons                Folder
    ak47                 ModuleScript: the weapon's definition
    ak47                 Model, same name: how it looks, in hand and on the floor
    Rifles               Folder: subfolders are fine
      m16                ModuleScript
      m16                Model
  Items                  Folder: same shape as Weapons
    Medkit               ModuleScript
    Medkit               Model
  Maps                   Folder
    de_example           Folder: a map, as Dev Tools makes them (a Model loads too)
  Systems                Folder
    Crafting             ModuleScript: a game feature's code (see Systems below)
  Gamemodes              Folder, optional
    Zombies              ModuleScript: a game mode, as Glacier1.Gamemode's own
                           ({ Name, Start, Stop, Status }); `gamemode Zombies` runs it
  Vehicles               Folder
    Sedan                Model: one vehicle; its attributes are its tuning
  Assets                 Folder
    R6Rig / Body / viewmodel, or any Model an item names as its heldModel
  NPCs                   Folder
    soldier              Configuration: an NPC kind's look and behaviour settings
                           (Dev Tools' NPCs tab; docs/NPC.md, Dressing a kind)
  MapTags                ModuleScript, optional: the tags the pack's systems read,
                           for Glacier Dev Tools (left where it is by the install)
  Sounds                 ModuleScript, optional: the pack's sound keys (Sounds, below)
  Commands               ModuleScript, optional: its console commands and its mod menu
                           page (Commands, below)
  Ammo                   ModuleScript, optional: ammo classes of its own (Ammo, below)
  ArmorSets              ModuleScript, optional: armour sets (docs/CLASSES.md, Armour sets)
  Materials/             Folder, optional: MaterialVariants (Materials, below)
  DevTools               ModuleScript, optional: the pack's own sections on Dev Tools'
                           Hooks tab (Dev Tools hooks, below); Studio only
  Games                  Folder, optional: several games in the one pack, each laid
                           out as all of this (Several games in one pack, below)
```

Where each part ends up:

| In the pack                         | Installed to                               |
|-------------------------------------|--------------------------------------------|
| `Weapons/<name>` module             | `ReplicatedStorage.GlacierContent.Weapons` (its model: `GlacierAssets`) |
| `Items/<name>` module               | `ReplicatedStorage.GlacierContent.Items` (its model: `GlacierAssets`) |
| a module's Model                    | `ReplicatedStorage.<name>`, where `ItemRegistry.Model` looks for it |
| `Maps/<name>`                       | `ReplicatedStorage.Maps`, so `loadmap` and `mp_startmap` find it |
| `Vehicles/<name>`                   | `ReplicatedStorage.GlacierContent.Vehicles`, so `vehicle_spawn <name>` finds it |
| `Systems/<name>`                    | `ReplicatedStorage.GlacierContent.PackSystems`, and started (below) |
| `Gamemodes/<name>`                  | `ServerScriptService.Glacier1.Gamemode`, where `gamemode <name>` and `mp_gamemode` find it; never over one the engine ships (Custom, GunGame). It can require modules under itself. Its table's `Description` is shown on the main menu's Packs page, and `MapTag` (a tag name) limits the maps offered there to those that have it |
| `Assets/<name>`                     | `ReplicatedStorage.GlacierAssets`          |
| `Assets/Props/...`                  | nowhere: a library to build maps from (Dev Tools' Props tab); what's put down travels in the map. It stays on the server (an asset pack's in `ServerStorage.PackProps`) for the mod menu's Model Menu to put copies down |
| `NPCs/<kind>`                       | `ServerStorage.NPCKinds`, unless the place has its own for that kind |
| `Behaviors/<name>`                  | `ServerStorage.NPCBehaviors` (server only), unless the place has its own of that name |
| `Sounds` module                     | `ReplicatedStorage.GlacierContent.PackSounds.<pack>`, merged into SoundKeys on the server and every client |
| `Commands` module                   | `ReplicatedStorage.GlacierContent.PackCommandModules.<pack>`: its commands registered on the server (and, `side = "client"`, every client); its page added to the mod menu |
| `Ammo` module                       | `ReplicatedStorage.GlacierContent.PackAmmo.<pack>`, merged into AmmoTypes the same way |
| `ArmorSets` module                  | `ReplicatedStorage.GlacierContent.PackArmorSets.<pack>`, read by ArmorSets on both sides |
| `Materials/<variant>`               | `MaterialService`, for every part in the game to use |

**What the engine needs from a weapon or item** is the module: a ModuleScript
that returns its table. Copy `docs/examples/Base/Weapons/ak47.luau` for a gun
and `docs/examples/Base/Items/Apple.luau` for anything else; the comments in
those two explain every field. (`docs/examples/Base` is the old repo starter
pack, kept to copy from -- grenades and a torch included -- but not built into
the place: the core content now comes from the Glacier1 Base Pack in PackList.) The module's name is the item's class: what inventories
store, what `give` takes, and the name its world model is found by.

The world model is optional. Without one the item still works, and is
invisible in hand and on the floor. Put it **beside** its module with exactly
the same name. Inside the module works too (any name; it is renamed on
install). A Model with no module of its name is ignored, with a warning.

**Held as something else:** `heldModel = "EntropyKit"` on the module makes
the hands -- first-person viewmodel and the puppet others see -- hold the
Model of that name at the `ReplicatedStorage` root instead of the item's own
(ship it in the pack's `Assets/`). For things too big to carry as
themselves: the Entropy Station pack's buildables are carried as a packed kit box.
The floor and anything placed still use the item's own model.

**Save models anchored**, as they sit in the world. Whatever is put in a hand
(yours in first person, the puppet others see, an NPC's) is unanchored on
the way, and any part held only by being anchored is welded to the held part
first, so a multi-part model comes along in one piece.

**Which part is held:** the model's `PrimaryPart`; without one, a part called
`Handle`; without that, its first part. Everything else in the model comes
along with it. (`GlacierModules/HandlePart`: code of your own that needs the
part asks `ItemRegistry.HandleOf(model)`, never for "the first part": on a
player's screen the parts can be in any order.)

**Where the hand holds it:** a `GripAttachment` in that part is the point, and
turn, that sits in the fist.
A model without one can say it on the module instead: `grip = CFrame.new(0,
0, 0.9)` (a CFrame in that part's space, what the attachment would hold).
With neither (a placeholder box), others see it held at its centre.
(In your own first-person hands: `holdLike`, below.)

**Charge-up weapons:** hold the trigger to charge, let go to fire (a
railgun). On the module:

```lua
fireMode = "charge",
charge = {
	time = 1.2,        -- seconds to a full charge
	minimum = 0.3,     -- of a full charge to fire at all: let go sooner and it cancels
	damageMin = 0.35,  -- damage at the minimum, times damage; a full charge does all of it
	maxHold = 0,       -- seconds it can be held full before it fires itself; 0: as long as you like
},
```

Sounds (all optional): `ChargeStart` plays as a charge begins and is cut
off on release (a wind-up), `ChargeReady` at full, `ChargeCancel` when let
go too soon. `viewmodelAnims.Charge` plays while it charges. A bar under
the crosshair fills as it charges -- grey until a release would fire, then
green, white when full. A reload, a swap, sprinting or diving cancels it.
The server times the charge itself, from the moment it hears it begin,
and deals the damage of the smaller of that and the client's own; a shot
under the minimum is refused before any ammo is spent. Dev Tools' **New
weapon** has a **Charge** kind, and **Stats** shows the charge settings
once `fireMode` is `"charge"`.

**Burst fire:** one pull fires a burst, then a pause:

```lua
fireMode = "burst",
burst = { count = 3, delay = 0.3 },   -- rounds a pull (2..10); seconds before the next pull
```

The rounds go at the weapon's `fireRate`. A reload, a swap, sprinting or
running dry ends a burst where it is.

**Shotguns:** `pellets = 8` makes one shot eight rounds, each with its own
path (through and off things as any round) and its own `damage`, spread
round the shot's direction within `pelletSpread` degrees (3). Each pellet
is rolled from the shot's seed, so your screen and the server agree.
Flying (ballistic) pellets each fly. One hitmarker for the shot, however
many pellets hit.

**Crosshair** (optional): anything that shoots or is thrown has one; a
`slot = "melee"` weapon, or one with a `range` under 20, has none, nor has an
item that is not a weapon. `crosshair = true` or `crosshair = false` in the
module decides it for that weapon.

**Reloads** (all optional; `ReplicatedStorage.GlacierModules.Reload` holds the rules):

```lua
chamber = true,            -- a round in the chamber: reloaded with rounds left it holds magSize + 1
reloadTime = 2.2,          -- seconds, with rounds left
reloadTimeEmpty = 2.8,     -- seconds from empty (the bolt or slide has to be worked)
reloadAnimFit = false,     -- optional: the Reload / ReloadEmpty animation plays as authored;
                           -- by default it is played at the pace that fills the reload time

reloadStyle = "shell",     -- ONE ROUND AT A TIME (shotguns, lever guns):
reloadStartTime = 0.4,     --   seconds before the first goes in
shellTime = 0.5,           --   seconds for each round
reloadFinishTime = 0.35,   --   seconds after the last before it can fire
```

From empty it plays `ReloadEmpty` (animation and sound) if the weapon has
one, else `Reload`. A shell-by-shell reload plays `ReloadStart`, then
`ReloadShell` for each round, then `ReloadEnd` (animations and sounds; any
missing are skipped, and with no `ReloadShell` animation, `Reload` plays for
each round). Each round, the last too, has its `shellTime`: make that as long
as the `ReloadShell` animation, or the next one cuts it short. Pulling the trigger with a round in stops it; so does a swap.
The server loads the rounds in step and stops with you. Dev Tools' **Stats**
has all of these: the burst rows show once `fireMode` is `"burst"`, the
shell timings once `reloadStyle` is `"shell"`.

**Recoil:** `recoil.pattern` is where each shot of a burst pulls the aim
-- absolute offsets in degrees (x right, y up), the first always zero so
the first round goes where you aim. Dev Tools' Weapons tab, **Recoil**,
draws it as the spray looks: drag a point, or click one and nudge it
(or type its numbers); add and remove shots, mirror it, make it narrower,
wider, lower or higher, smooth it, or start from a preset (Climb,
S-curve, Zigzag, Kick); **Save pattern** writes it into the module.

**Clicking fast:** a semi-auto fires on the press, never on a held
trigger. A click made just before it's ready to fire again -- up to
`wp_trigger_buffer` seconds early (0.15; Settings > Gameplay > Early click
grace) -- isn't lost: it fires the moment the gun can. The fire rate stays
the gun's; only a click a hair too soon is kept. A reload, a swap or a
sprint in between drops it.

**First-shot kick:** a camera jolt on the first shot, so a sniper feels
heavy -- every shot of a semi-auto (`isAuto = false`), the first of each
burst of an automatic (after a pause longer than one and a half shots). The
view only: the round went where you aimed, so first-shot accuracy stays,
and the crosshair shows where the gun still points while the view is up.
It snaps up in 0.03 s and eases all the way back over `kickRecover`. Off
unless the weapon says so:

```lua
recoil = {
	firstShotKick = 3,       -- degrees the view kicks up
	firstShotKickYaw = 0.5,  -- degrees sideways, either way at random
	kickRecover = 0.35,      -- seconds to settle back
	...
},
```

The Recoil section has it as a switch with the three numbers; the
Sniper and Charge templates kick.

**Aimed down the sights or scoped**, a shot gets only part of the recoil
pattern (`weapon_recoil_ads_scale`, 0.35) and of the first-shot kick
(`weapon_recoil_ads_kick`, 0.35). The server rebuilds the shot the same
way. A gun can set its own: `recoil.adsScale = 0.5`, `recoil.adsKick = 0.2`
(1 is as from the hip).

**Spread**: the part that walking adds is halved, from the hip and aimed
alike (`weapon_spread_move_scale`, 0.5); aimed down the sights or in a
scope, all of it is halved again on top (`weapon_spread_ads_scale`, 0.5)
-- so moving with the sights up is half what it is from the hip, and a
scope's own spread (`scope.spread`) is halved too. The server rolls the
same cone.

**Rockets, grenades, special weapons and blasts** go through player clips
(the `PlayerClip` attribute: a prop's collision brush, a Zombies window)
as rounds do (`BulletPath.CastPastClips`); PlayerOnlyClip and NPCClip
parts are never met by them at all.

**Maps made of meshes** (1.3.0): tag a mesh, or the model or folder it is in,
`WalkMesh` (Dev Tools: *Walk on mesh*) and players and NPCs meet its own shape;
without it they go through meshes and need boxes. A script may tag one it makes
while the game runs. See *What players walk on* in the README.

**Animation and sound ids:** the Weapons tab's **Animations & sounds**
lists the module's `viewmodelAnims` and `sounds`, a row each: paste an id
(a number, `rbxassetid://...`, or a link) and press Enter -- only that id
is rewritten, the rest of the entry (`looped`, `volume`, `netKey`...) as
written; **Play** to hear a sound (at its volume); **x** to take one out.
The box after a sound's id is its **volume** (0.5 when empty; Enter to
write it): what you hear of it, and what others hear of it too -- a
sound with a netKey plays for everyone at its module's volume, not the
sound key's. Add one from the
list (Idle, Walk, Fire, Reload, Inspect, Charge...; ChargeStart, DryFire,
Reload...; or Other... with a name of your own).

**Heard by everyone without a netKey:** a weapon sound with no `netKey`
(or one no pack registered) gets a sound key of its own, `w_<class>_<sound>`
(`w_M1911_Fire`), worked out from the installed weapons on the server and
every screen. So a gun's shots, reloads and the rest are heard by the
players around it, and an NPC firing it uses the gun's own Fire sound, not
the engine's stand-in. A netKey is still how you pick a shared key (one
sound for a family of guns, a distant version).

**A distant shot:** `sounds.FireDistant` -- `{ id = ..., volume = ... }`,
or `{ netKey = "<a sound key>" }` -- is what others hear of the gun past
its Fire sound's range, out to its reach (docs: README, Sound). Without
one, or if it will not load, they hear `Fire` itself, muffled by the
distance. It goes with the gun: it needs the gun's `Fire` to have a
netKey, and a SoundKeys `distant` (or `<key>_distant`) sound for that key
comes first.

**Animating a weapon:** Dev Tools' Weapons tab, two sections, in order
(a gun then has a third, for where its shots and cases leave it -- below).

1. **Make it animatable** (step 1). A weapon is animatable when:
   - one piece is **Held** -- the hand grips it and everything hangs off
     it (the body, the frame); its part becomes the weapon's root, its
     `PrimaryPart`;
   - each piece that **Moves** (a bolt, a magazine, a slide) is joined to
     the root by a Motor6D, where it sits now, which the Animation Editor
     keys;
   - everything else is **Fixed** (welded).

   A *piece* is what is directly in the weapon: a part, or a Model -- the
   whole Model is one piece (its PrimaryPart, or its biggest part, takes
   the joint; the rest is welded to that). Put parts that move together in
   one Model: a magazine and its rounds, a body of many unions.

   Pick the weapon, or select its Model anywhere and press **Use selected
   model**. Each piece has a row: click its name to select it, and
   **Held** / **Moves** / **Fixed**. It starts as a guess -- Held is what is
   named like a body or frame (else the biggest piece), Moves is what is
   named like `Mag`, `Bolt`, `Slide`, `Trigger`, `Release`, `Charging`... --
   and **Selected move** sets what you have selected to move. Then **Make
   animatable**. It is done on the weapon's own model, so the game holds it
   with the same joints; the list follows the model as you rearrange it.
   Make it animatable again to change your mind: joints it made (and the
   WeldMotorize script's) are replaced, and an old joint that would hold a
   moving piece still is taken out. Animations find a joint by the name of
   the part it moves, so give moving pieces names of their own.
2. **Animation rig** (step 2): press **Make animation rig**.
   The game's first-person arms (`ReplicatedStorage.GlacierAssets.viewmodel`; else
   `R6Rig`; else a box body) appear in front of the camera with a copy of
   the weapon in the right hand, joined by the `WeaponGrip` Motor6D the game
   builds (C0 the arm's `RightGripAttachment`, C1 the handle's
   `GripAttachment`), and the camera moves to where the game's eyes are.
   A weapon with no grip yet is left loose near the hand and selected, with
   **both arms held out ahead** the way a gun is held, so it is easy to put
   in the hand: move it where the hand should hold it and press **Lock grip
   here**. That becomes a `GripAttachment` on the handle -- on the rig's
   copy and on the weapon's own model, so the game holds it there too --
   and the arms go back down with the weapon in hand. The grip is the
   hand's (the weapon against the arm's `RightGripAttachment`), so the arms
   being raised changes nothing about it, and the shoulders are put back
   exactly as they were before you animate. **Move weapon** frees it again
   (the arms out ahead once more).
   Applying step 1 again later remakes the rig's copy from the weapon,
   held as before.
3. Animation Editor (Avatar tab), click the rig, animate the arms and the
   weapon, publish, and put each id in the module's `viewmodelAnims`
   (`Idle`, `Equip`, `Fire`, `Reload`, `Inspect`, ...).

**Eyes** puts the camera back at the eyes; **Remove** deletes the rig.

<a name="r15-animations"></a>
**An animation made for R15** does nothing here: bodies and arms are R6 (also with
`avi_r15 1`, which plays R6 animations on R15 bodies: [R15.md](R15.md)). Dev
Tools' **Anims** tab makes an R6 one from it, for a weapon, an item or an NPC:

1. Paste its id or link and press **Load**, or select it in the Explorer (the
   animation, an Animation object, or a rig whose saves are wanted) and press
   **Take what is selected**. Roblox only hands over animations that you, your
   group or Roblox itself own.
2. Look at the two side by side, and change **Fit** where it is off. An R6 arm
   or leg cannot bend: it points at where the hand or foot was. **Slide** lets
   a bent one go back into the body so that it ends there too (legs do a
   little by themselves, so that a crouch stays on the floor).
3. **Make the R6 animation**. It goes into `ServerStorage.R6Animations`, a
   KeyframeSequence the Animation Editor can open on an R6 rig.
4. **Publish to Roblox**, and paste its id where it goes. The button needs
   Studio's setting *Allow Local Plugins To Create Assets*; without it,
   Studio's own upload window opens instead. Made again, it can be published
   over the same id, so nothing that uses it has to change.

Events and named keyframes come along, and so do a gun's own parts (a
magazine, a bolt), on the arm that held them. Elbows, knees, fingers and faces
do not: R6 has none. `plugin/R15ToR6.luau` is the maths,
`tools/test_r15tor6.lua` its test.

**Muzzle & shell eject** (step 3, guns only): the two Attachments the game
looks for on a weapon's model.
- **`MuzzleAttachment`:** rounds, tracers and the muzzle flash leave from
  it. Placed facing down the barrel (its look), its top up.
- **`ShellEject`:** spent cases fly out along its yellow arrow (Axis), a
  little up.
- **Guess both / Guess muzzle / Guess eject:** puts them by the model's
  shape, held as the hand holds it (its `GripAttachment`): the muzzle on the
  front face of whatever reaches furthest forward (the slimmest of near
  ties: the barrel, not a sight), the port on the right side a little ahead
  of the grip at the barrel's height, its arrow pointing out to the right.
  Without a grip it can't be sure which end is the front, and says so; lock
  the grip in step 2 first.
- **Place by hand:** a copy of the gun appears far above the map (never
  saved with the place), side on with its right side to the camera, both
  points marked (orange the muzzle, its stick the way it faces; yellow the
  eject, its stick where cases fly). Select one, move and turn it with
  Studio's Move and Rotate tools, then **Save** copies where they are onto
  the weapon's own model (on the same parts when it can tell, else its
  handle). **Cancel** changes nothing.
- The section says where each is now and which way it points. Every change
  is one Ctrl+Z, and the Bullets tab's shot test fires from them.

**Where it sits in first person:** `viewmodelOffset` on the module moves
the viewmodel (arms and weapon) for this weapon only, on top of the
player's own viewmodel settings: a CFrame in the camera's space (x right,
y up, z back toward you), or a Vector3 for position alone.

```lua
viewmodelOffset = CFrame.new(0.1, -0.05, 0.2) * CFrame.Angles(math.rad(0), math.rad(4), math.rad(0)),
```

**Where a body holds it, moved:** `bodyOffset` on the module moves a body's
**arms, and the weapon in them, together**. That is your own body in third
person, how everyone else sees you, and an NPC's. The first-person viewmodel
is never moved.

```lua
bodyOffset = CFrame.new(0, -0.5, -0.8) * CFrame.Angles(math.rad(0), math.rad(0), math.rad(0)),
```

It is a CFrame in the torso's space (x right, y up, z back), applied on
top of the animation and the aim (a Vector3 for position only). Use it for a
weapon whose first-person animations, played on a body, hold it where a
body's arms should not be.

**One arm at a time:** `bodyOffsetRight` and `bodyOffsetLeft` move only that
arm, on top of `bodyOffset`. The weapon is in the right hand, so it goes
where the right arm goes. For an animation that never touches the left arm,
or already has it right, leave `bodyOffset` unset and use only
`bodyOffsetRight`: the left arm stays where its animation has it.

**Held still on a body:** a body (yours in third person, everyone else's
view of you, an NPC's) plays an arms-only copy of the weapon's animations,
and that copy still keys what hangs off the arm: the gun's grip and its
moving pieces. First-person animations are made for the viewmodel's joints,
not a body's, so played there they could turn the gun over in the hand and
throw pieces off it. A body therefore holds the gun **still, as built**, in
its `GripAttachment`: its grip a Weld, and every part of the gun welded
straight to its handle where the model has it (the layout the Dev Tools
preview and the Mystery Crate show), its own joints and constraints taken
out of the copy so none can carry a piece off. The same goes for a gun on a
back or a hip. If a part of the model the game loaded is stored far from
its handle (over 25 studs), the output says so once, naming it. A weapon
with body animations of its own (`puppetAnims` with something in it) is
animated as they say; `bodyAnimatesGun = true` (or `false`) on the module
decides either way.

**Turned in a body's hand:** `bodyGrip` turns (and moves) the weapon in a
body's hand only, in its grip's space: for a gun whose `GripAttachment`
suits your first-person hands while bodies hold it upside down or askew.

```lua
bodyGrip = CFrame.Angles(0, 0, math.rad(180)),   -- turned over in a body's hand
```

It doesn't touch your own first-person hands, or the gun on a back or a hip.

**Every copy on a body is laid out as Studio shows the model.** A body's
gun (yours in third person, everyone else's view of you, an NPC's) and a
holstered one are copies of the weapon's model, each joint set to hold its
pieces where they were built. A joint in the model that reaches outside it
-- to a part of a rig in the workspace, or of the pack in ServerStorage --
is cut on those copies and the piece welded where it was built: on the
server such a joint left a piece across the map, or holding on to nothing
so it fell away, while your own screen showed the gun whole. The output
says so once per weapon, naming the joints; rig the model again (Dev Tools,
Weapons, **1. Make it animatable**, on its own model) to fix it at the
source.

**Carried, not held**, the weapon is shown on the body too: slung on the
back or holstered on a hip, by its sort, or where its `holster` says, moved
by `holsterOffset` (README, *Gear on the body*; Dev Tools' Holster view).

**On a ladder** none of them apply: both hands are on the rungs, so the
arms drop every body offset (and stop aiming) while climbing, easing out as
you get on and back in as you get off -- on your body and everyone else's.

To find the numbers, hold the weapon in third person and run, with
`sv_cheats 1`:

- `weapon_bodyoffset x y z [rx ry rz]` (studs, degrees) moves both arms on
  every body holding the weapon, at once, and prints the line to paste into
  the module.
- `weapon_bodyoffset_right` and `weapon_bodyoffset_left` move only that
  arm, on top of the first.
- Any of them on its own shows the current value.
- `weapon_bodyoffset_reset` goes back to the module's, all three.
- `weapon_bodygrip rx ry rz [x y z]` (degrees, studs) turns the weapon in
  every body's hand at once (`0 0 180` turns it over) and prints the
  `bodyGrip` line for the module; on its own it shows the current one;
  `weapon_bodygrip_reset` goes back to the module's.
- `weapon_joints [name]` lists what holds each part of the weapon's model
  (the one in your hands, or by name) as the server sees it: each part's
  joints, anything joined OUTSIDE the model, parts anchored, unseen or not
  joined at all, and a joint that would put its part away from where it was
  built. Paste it when a gun has pieces missing or out of place on bodies.

**First person, held like another weapon:** `holdLike = "Knife"` on the
module makes your own hands hold it as that weapon is held: its viewmodel
animations (when the item has none of its own), its grip, the item's longest
side along the blade and the hand as far along it, in proportion. The held
part is renamed to that weapon's handle (`Handle`) in your viewmodel, so the
animations that move the knife move it too. An item with no viewmodel
animations of its own is held like `cl_holdlike` (default `Knife`) without
saying so; otherwise the arms hang at your sides in the plain idle with the
item out of view. `cl_holdlike ""` turns that off. With nothing to hold it
like, it is held by one end, the rest out past the fist.

`holdAt = Vector3.new(0, 0, -0.9)` beside it, a point in the held part's own
space, says where along it your hand closes; without it, as far along as the
other weapon is held along its own length.

The module is required on the server **and on every client**, so anything at
its top must be safe on both. `ReplicatedStorage.Glacier` is; a
ServerScriptService module is not.

## Several games in one pack

A pack can hold more than one game, with a `Games` folder. Each child of it is a game,
laid out exactly as a pack is:

```
MyGame
  PackInfo               { Name = "MyGame", Author = "you", Version = "1", Glacier = "1.11.0" }
  Weapons, Items, Maps, Camos, Assets, Sounds ...
                         what the games share, if anything: any part of a pack
  Games                  Folder
    Survival             a game: PackInfo (its Name, Hub and Gamemode), Gamemodes, Systems,
                           Maps, Sounds, Commands, MapTags, DevTools ...
    Versus               another
```

It is one thing to keep, sync, publish and update. To everything else **each game is a pack
by its own name**, as if it stood alone: what players have saved under it, its guns' ids
(`Survival/Crossbow`), `pack_load Survival`, `Glacier.OpenPacks("Survival")`, its tags, its
own weapon balance and its page in Dev Tools. So two packs can be put together, or taken
apart again, with nothing lost and no code changed.

- **The main menu** has a line for each game with a `Hub`, and a server installs only the one
  it plays. Custom games do not offer the pack itself to turn on: only its games.
- **What is beside `Games`** is for all of them. It goes in with the first one that is
  installed, before it. Maps there are official for each game they suit.
- **Glacier, Version and Author** can be left out of a game's PackInfo: the pack's are used.
- **At Play in Studio** the game with its Autoload ticked (Dev Tools, Packs) is installed.
  Ticking one unticks the others: two at once would both start their mode.
- **From Roblox** (PackList, Load by id) it is one asset. The first game that is not
  `Enabled = false` is installed; if all are, they wait for the main menu or `pack_load`.
- A game's name has to be its own: not the pack's, nor another pack's. Dev Tools' Check tab and
  `tools/check_place.py` say so, and when a game has no PackInfo.
- A game has no `Games` of its own.

In Dev Tools the Packs tab shows `MyGame / Survival`, and NEW IN has **Game** for another one.
[Enfrosted](https://github.com/HuzzySnuzzy/Glacier-Enfrosted) is made this way: Zombies and
Multiplayer.

## Classes, projectiles and gear

A weapon can say which class it fights as (`class = "rogue"`), throw or
fire something that flies (`projectile = { speed, gravity, ... }`; with
`heal` it is a healer's heal-or-harm bolt), and an item can be **gear**,
worn rather than held:

```lua
gear = {
	slot = "head",   -- head, body, legs or accessory
	bonuses = { rogue = { damage = 0.1, stealth = 100 } },
},
```

A piece can also be in an **armour set** (`gear.set = "Riot"`, or listed in
the pack's `ArmorSets` module), whose bonus counts only with every piece on,
and can change how you look worn (`gear.look`: shirt, pants, t-shirt and
accessory catalog ids).

A pack's system decides how gear goes on (Entropy Station: Wear in the bag),
then calls `Glacier.Wear(plr, slot, class)`; the engine does the rest. An
item with `material = n` is worth n at an engineer's depot. All of it is in
[CLASSES.md](CLASSES.md).

**In Dev Tools' Items tab:** **New armour** makes a piece (slot, bonuses, set,
clothing and accessory ids, one box for its model); **Armour sets** edits the
pack's `ArmorSets` module (pieces, set bonus, description); **Recipe** (Items
and Weapons tabs) writes what the picked item or weapon is made from into its
`survival.recipe`: inputs and counts, the station, how many it makes.

## Ammo

Guns reload from **ammo by class**, not by calibre: one pool per class of
weapon, shared by every gun of that class the player carries. Pick up rifle
rounds once and both rifles reload from them.

```lua
-- in the weapon's module
magSize = 30,
maxReserve = 90,      -- the rounds the gun comes with, put in the pool as it is taken
ammoType = "ar",      -- pistol, smg, ar, shotgun, lmg, sniper
```

| class     | name           | most carried | a box holds |
|-----------|----------------|-------------:|------------:|
| `pistol`  | Pistol Ammo    | 120 | 30  |
| `smg`     | SMG Ammo       | 180 | 45  |
| `ar`      | Rifle Ammo     | 180 | 30  |
| `shotgun` | Shotgun Shells | 48  | 8   |
| `lmg`     | LMG Ammo       | 300 | 100 |
| `sniper`  | Sniper Ammo    | 30  | 10  |

- **Taking a gun** (given, picked up, from a loadout, out of a backpack)
  puts the rounds it carries in the player's pool for its class, as far as
  they fit; what does not fit stays with the gun and is spent after the pool.
- **Reloading** takes from the pool first, then the gun's own. The HUD shows
  the two together, with the class after the gun's name as you take it up.
  Which round it draws the magazine in goes by the class; `hudRound =
  "shell"` in the gun's module picks one (pistol, rifle, shell, big, rocket,
  rod, knife).
- **A loadout** is the whole kit, rounds included: it empties the pools and
  refills them from the guns it gives. **Dying** loses the pools with the
  guns. Entropy Station keeps them in each player's save.
- **A gun without `ammoType`** keeps a reserve of its own, as before.

**Ammo boxes:** tag a part or model **AmmoBox** with `AmmoType` (and, if you
like, `AmmoAmount` and `AmmoRespawn` seconds). It gets a "Press E to take" prompt;
the player takes as much as they can carry, the rest stays in the box, and
an empty box hides until it respawns -- or, with `AmmoOnce`, is gone for
good (a box dropped on the floor). Dev_Baseplate has a button by the
spawns, west of the fixtures, that drops a box of every ammo type there
is -- the engine's and every installed pack's -- on the bench beside it;
pressed again, the last lot goes and a fresh one drops.

**From code** (server): `G.GiveAmmo(plr, "ar", 30)` (returns how many fit),
`G.TakeAmmo`, `G.AmmoOf(plr, "ar")`, `G.AmmoPool(plr)`; the classes are
`G.AmmoTypes`. Console: `ammo_list`, and `give_ammo <class|all>
[rounds]` with cheats on.

**A pack's own classes** go in an `Ammo` module at its top level:

```lua
return {
	plasma = { name = "Plasma Cells", short = "PL", carry = 60, box = 20 },
	ar     = { name = "5.56 Rounds", carry = 210, box = 30, replaces = true },
}
```

Keys are lower case. A key that is already taken is refused unless the
entry says `replaces = true`. Refusals are printed with the pack's install
and listed by `ammo_list`. Dev Tools' Weapons tab can add a class to a pack
(checked the same way first) and give a gun one.

**Making and tuning a gun in Studio:** Dev Tools' **Weapons** tab writes a
whole weapon module from a name and a kind, then edits it field by field --
only the value you change is rewritten; comments and everything else stay.
Its preview shows the gun in the viewmodel's hands from your eyes, from the
side against your head and torso, and on the body, posed by its own
animations. Move it there and Save writes `viewmodelOffset` (first person,
x right / y up / z back, on top of the player's viewmodel settings) and the
body offsets below.

**A game mode's own weapon numbers:** a mode can change weapons while it
runs and leave the modules alone -- `Glacier.ApplyWeaponBalance(source,
{ ak47 = { damage = 50, maxReserve = 300 }, ["Pack/USP"] = { damage = 40 } })`
on the server (and every screen, late joiners too, and any upgraded or
kitted copy of those guns, scaled as the copy is), and
`Glacier.ClearWeaponBalance(source)` to put the modules' back. Zombies
keeps its own in `Gamemodes/Zombies/Balance` ([ZOMBIES.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/ZOMBIES.md), Weapon
balance), and Multiplayer in `Gamemodes/TeamDeathmatch/Balance` ([MULTIPLAYER.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/MULTIPLAYER.md)),
edited in Dev Tools' Balance with the pack picked (one set for all of a
pack's modes, kept in the mode its PackInfo names as `Gamemode`). The sheet lists
every stat that changes how a weapon fights (`plugin/Balance.luau`, FIELDS):
its reload style and shell times, limb damage and blast too.

## Materials

A pack's `Materials` folder holds MaterialVariants (sub-folders are fine).
At install each goes into the `MaterialService`, where any part uses it by
name (its `MaterialVariant`), on the server and every client alike.

- **Matched as Roblox matches them,** by name and base material: one the
  place already has is kept over the pack's; an earlier pack's is replaced.
- **`Override = true`** (an attribute on the variant) also makes it the look
  of every part of its base material, as MaterialService's override for it.
- **Footsteps and impacts** follow the variant's base material: a metal
  sheet sounds and sparks as Metal.

**In Studio**, a MaterialVariant only works from the MaterialService, so to
build with a pack's (Material Manager, a part's MaterialVariant), the pack's
row in Dev Tools has:
- **Mats to Studio:** copies the pack's materials into the MaterialService,
  marked as the pack's. At Play the pack's own replace those copies, so the
  pack stays the one true copy.
- **Save mats:** copies the edits made there (Material Manager) back into the
  pack's `Materials`. With MaterialVariants selected (ones made in Material
  Manager), it moves those in too.

## Sounds

A pack's own sound keys go in a `Sounds` ModuleScript at its root, in the
shape of `ReplicatedStorage.GlacierModules.SoundKeys`:

```lua
return {
	vault_open = { ids = { "rbxassetid://1234567890" }, volume = 0.7, range = 60 },
	zed_groan  = { ids = { 111, 222, 333 }, volume = 0.8, range = 90 },   -- one at random
	door_open  = { ids = { 444 }, volume = 0.5, range = 60, replaces = true },
}
```

Play them like the engine's -- `G.SoundKeyAt("vault_open", position)`, a
door's `MoverSoundOpen = "vault_open"`, an NPC kind's `sounds` -- once the
pack is installed. The install puts the module in
`ReplicatedStorage.GlacierContent.PackSounds`, and `SoundKeys` merges every pack's on the
server (which then lets the keys through the sound relay) and on every
client (which plays them), the same way on both, in install order.

**What keeps it safe:**

- A key the engine or an earlier pack already has is **refused**, unless the
  entry says `replaces = true`. Then it takes over, and the sound it
  replaced stays as its fallback (`<key>__engine`): an id of yours that will
  not load plays the old sound, not silence.
- Key names are letters, digits and `_`, starting with a letter, up to 64.
  Ids are numbers, `"rbxassetid://<number>"` or `"rbxasset://..."`, up to
  16; one that is not is left out, and an entry with none is left out.
  `volume` is kept to 0..4, `range` to 1..2000 studs, `rate` to 0.25..4,
  `speed` (its playback speed, as Studio's PlaybackSpeed) to 0.05..4; `eq`
  is an equalizer over it, `{ low = -8.9, mid = 0, high = 0 }` in dB
  (-80..10), as Studio's EqualizerSoundEffect; a `fallback` must name a key
  that exists. For one played with `UiSound` (heard from no place; README,
  Sound): `voices` (1..8), `gap` (seconds), `by` and `on` (settings). Anything
  else in an entry is ignored.
- What was refused or changed is printed with the pack's install notes, and
  `sound_list` in the console lists the packs' keys and every problem.

**In Studio**, Dev Tools' Code tab has a **Sounds** section: choose the
pack, type the key and its ids, **Preview** to hear it, **Add** -- it is
checked by the same rules first (taking over a key needs **Replace**), then
written into the pack's `Sounds` module as one line, the rest of the module
left as it was, as one undo step. The Check and Code tabs report what the
install would refuse, at its line. Autocomplete inside `SoundKeyAt("` offers
the packs' keys, labelled with their pack; and a pack's code that plays
another pack's key is warned about -- it is only there while that pack is
installed. A door whose `MoverSound*` names no key is found too.

## Commands

A pack's own console commands -- and its page in the mod menu -- belong in
the pack, not the engine: a ModuleScript named **`Commands`** at the pack's
root (`ReplicatedStorage.GlacierModules.PackCommands` reads it).

```lua
return {
	commands = {
		zombies_points = {
			help = "give points: zombies_points 5000 [player]",
			args = { "number", "string?" },   -- Config.Command's arg types
			cheat = true,                     -- needs sv_cheats
			level = "VIP",                    -- least mod menu level to run it from the menu (Admin)
			side = "server",                  -- or "client": runs on the player's own screen
			run = function(ctx, amount, name) ... return true end,
		},
	},
	-- Commands the pack defines in its system: the menu may run them at these levels.
	levels = { entropy_give = "VIP" },
	-- Its page on the mod menu's main page.
	menu = {
		title = "Zombies Menu", level = "VIP",
		items = {
			{ label = "+10,000 Points", run = "zombies_points 10000" },
			{ label = "Power", run = "zombies_power", on = function(player) return ... end },  -- ON/OFF
			{ label = "Rounds", items = { ... } },                                            -- a submenu
			{ label = "Here only", run = function(player) ... end },                          -- on the screen
		},
	},
}
```

- **Names** are letters, digits and `_`, up to 48. One the engine (or an
  earlier pack) already has is refused and reported, never replaced, so a
  pack cannot break `god` or `give`. Prefix yours with the pack's name.
- **The help** says which pack a command came from (`help`, `find`).
- **Both sides require it**: keep anything only the server may touch
  inside the `run` functions (the Zombies pack finds its game mode there).
- **The mod menu** lists each pack's page on its main page, for players at
  the page's `level` or above. Every item runs a console line, which the
  server checks against the command's `level`.
- A system can still call `Config.Command` itself (Entropy Station's
  `entropy_give` does, to reach its bags); `levels` puts such a command on
  the menu.

## Vehicles

A vehicle is one Model, and **its attributes are its data**. Set `MaxSpeed`
to 130 on the model and that car does 130; `HP`, `Mass`, `Label` and every
other handling, sound and look setting works the same way, by its friendly
name or its field name. `vehicle_attrs` in the console lists them all. A
name `VehicleDefs` already knows (`sedan`, ...) starts from that class's
numbers; any other name starts from the defaults, so a new car needs no
code at all.

The model needs the structure `VehicleDefs.Build` documents: a part named
`Chassis` (or a PrimaryPart) and a `Wheels` folder. Vehicles are matched by
name without regard to case, so a later pack's `car` replaces an earlier
`Car`.

Install checks every attribute: one that is not a vehicle setting, or
holds the wrong type (a string where a number goes), would be ignored
without a word when the car spawns, so it is warned about once, when the
pack goes in. The attributes the engine itself sets on a spawned car
(`Class`, `VehicleId`, `SeatCount`, `Seat1`...) are left alone.

## Systems

Items, maps and vehicles are content. Crafting, a shop, a mode's own rules
are CODE, and a pack carries code as a **system**: a ModuleScript in
`Systems/` returning

```lua
return {
	Server = function(ctx) ... end,   -- once, on the server
	Client = function(ctx) ... end,   -- once, on every client
}
```

`ctx` is `{ Glacier = <the facade>, module = <the ModuleScript> }`. Either
half can be left out. Keep each half in a child module and `require` it from
inside the function, so neither VM loads the other's code; anything at the
top of the system module itself runs on both. Reach those child modules with
`script:WaitForChild("Client")`, not `script.Client`: a pack loaded mid-game
reaches clients in pieces. (The engine also waits for a system to stop
arriving before starting it, but a WaitForChild costs nothing.)

**When they start.** The server half runs as soon as its pack is installed:
the repo's packs at boot, a pack on Roblox when it arrives, a `pack_load`
mid-session at once. Content from packs installed later still reaches it --
ItemRegistry watches its folders -- so look items up when you need them
rather than caching a list at start.
Each client starts every client half it finds, including systems that arrive
after it joined -- so a client half can start before its server half has.
Reach the server through remotes the server half publishes with
`Glacier.EnsureRemote`, and wait for them with `Glacier.Remote(name, timeout)`.
Each half runs in its own thread: one that errors is reported and does not
stop the others.

**Time.** Count gameplay time in game time, so the system follows
`host_timescale` as the rest of the game does. Use
`Glacier.GameClock`:

- `Now()`, instead of `os.clock()`;
- `Wait(s)` and `Delay(s, fn)`, instead of `task.wait` and `task.delay`;
- `Debris(inst, s)`, instead of `Debris:AddItem`;
- `Shared()`, instead of `workspace:GetServerTimeNow()`, for a moment the server
  and the screens must agree on.

What counts on the real clock runs on while the game is paused.

For a big moment of your own in slow motion, call `Glacier.SlowMotion("kill")`
on the server (docs/ARCHITECTURE.md, Time).

Keep the real clock for rate limits on what clients send, and for UI.
Entropy Station's needs, breath and refills run this way.

**Loading a pack with systems mid-game respawns everyone playing**, two
seconds after it installs, so the systems set each player up as they would on
a normal spawn (`sv_pack_respawn 0` leaves players where they are).

**What a system can use**, beyond the facade:

| Hook | What it is for |
|------|----------------|
| `Glacier.On("Used", fn(player, instance))` | server: +use on anything tagged `GlacierUse`, already range-checked. Set `UseVerb`/`UseLabel` attributes for the prompt. |
| `Glacier.On("Triggered", fn(trigger, who, hook, kind, dt))` | server: someone in a trigger zone (hook `OnEnter`, `OnStay`, `OnLeave`), for zones of a pack's own (docs/MOVERS.md, Triggers) |
| `Glacier.SetUpsideDown(player, on, thisLife)` | server: gravity the other way up for that player, body, view and all (docs/MOVERS.md, Upside down). `true`, `false`, or `nil` for as `sv_upsidedown` has everyone; `thisLife` true: until they die. `Glacier.IsUpsideDown(player)` on either side. Needs Glacier 1.9.0 |
| `Glacier.Cutscene(cframe, seconds, opts)` | client: the camera cut to a shot for a few seconds -- `opts.flash` (white in and out, on), `opts.fov`, `opts.shake`, `opts.lookAt`; `nil` ends it. The game's own camera is untouched underneath (Zombies' teleporter) |
| `Config.Define(name, default, flag)` | add cvars; a name that exists is left alone, so both halves can define it |
| `Config.Command(name, spec)` | console commands, as the engine's own |
| `Input.DefineCommand(cmd, { label, order, modalPassthrough, touch, icon }, key)` | client: a bindable command, listed in Controls, on `key` if that key is free; `touch = "BAG"` also gives it a button on a phone's top row (docs/MOBILE.md); `icon` is its picture on the engine's instrument when it is on the d-pad |
| `Input.Claim(command, onPress, onRelease)` | client: borrow a command (left click to place instead of fire); returns the function that gives it back |
| `Input.SetModal(owner, open)` | client: free the cursor for a panel |

A system replaced by a later pack before it starts is simply the later one.
One that has already started keeps running until the server restarts.

The Entropy Station pack ([ENTROPY_STATION.md](https://github.com/HuzzySnuzzy/Glacier-Entropy-Station/blob/main/docs/ENTROPY_STATION.md)) is a complete example. The Zombies
pack ([ZOMBIES.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/ZOMBIES.md)) is the other kind: its rules are a **game
mode** (`Gamemodes/Zombies`), and its system is only the HUD and its lobby
(the screen before a game, in place of the main menu: `Glacier.CoverMenu`).

### Hooks a system can pull on

- **Player modifiers: `Glacier.SetModifier(player, source, key, value)`**.
  Several systems change the same thing about a player, so each sets ITS
  OWN value under a source name and the attribute is them combined: numbers
  multiply, booleans are on while any source says so. nil takes yours
  away; `Glacier.ClearModifiers(player, source)` takes all of yours;
  `Glacier.ModifierOf(player, key)` reads them. Never `SetAttribute` these
  keys yourself, or you undo everyone else's:
  - **`MoveScale`** multiplies how fast they move: 0.8 is a fifth slower.
    Entropy Station's tiredness ("entropy_needs") and Zombies' Fleet Foot
    ("zombies_perks") both use it, and stack.
  - **`SprintTime`** stretches a sprint where `sv_sprint_time` limits it:
    2 sprints twice as long (Zombies' Fleet Foot).
  - **`ReloadSpeed`**: 2 reloads twice as fast (both sides time it).
  - **`Frozen`** stops their movement; Entropy Station's sleep and the mod
    menu's freeze both use it, and neither undoes the other.
- **`Glacier.SetScoreColumns(list)`**: the scoreboard's columns while your
  mode runs, each `{ attr, label, low, wide, short }` read from an attribute on
  every Player (`wide`: only on the big one, not in the corner; `short`: 12.5K,
  3.4M, for money), or `KD`,
  worked out from `Kills` and `Deaths`; nil when you stop puts the engine's
  kills, deaths and K/D back. Zombies shows points,
  kills and downs this way.
- **`Glacier.ShowScoreboard(info)`** (client): the big scoreboard up without
  Tab, for the end of a match, until it is called with nil. `info`: `title`
  and its `color`, `under`, `right` (rich text), each optional.
- **`Glacier.ScoreBot(key, fields)`**: a scoreboard row for a bot (a
  companion soldier): tagged BOT, ping 0. `fields` are `DisplayName`,
  `Team` (a team's name), `NameColor`, `Dead`, and the attributes your
  columns read; call it again to update, with nil to remove it.
- **`Glacier.AddMenuButton(text, onClick, order)`** (client): a button in
  the main menu under Options, for your pack's own page; `Glacier.MenuOpen()`
  to close the page with the menu. Entropy Station's station page uses it.
- **`Glacier.ThirdPerson(on, studs)`** (client): into third person, or back to
  first, for a mode that starts in it. The player's own key goes on working.
  With `sv_camera_zoom` on (scroll to zoom, any mode can turn it on:
  [CAMERA.md](CAMERA.md)), `studs` is how far out.
- **`Glacier.Look()`** (client): the way what you do goes, a unit Vector3 from your eyes.
  The camera's look -- or, scrolled out with the camera loose
  ([CAMERA.md](CAMERA.md#round-your-avatar)), towards the cursor or straight ahead of you.
  Use it instead of the camera's own look for anything a pack aims itself.
- **`Glacier.AmmoFace(face)`** (client): your own ammo HUD in place of the
  engine's magazine, count and grenades. `face.draw(now, held, grenades, low)`
  is called each frame the HUD is up, `held` being what is in the hands
  (`class`, `stats`, `mag`, `reserve`, `stack`, `reloading`) or nil (a fifth
  argument: how many tactical grenades). The engine still writes the gun's name
  (not with `face.names = true`), its XP and rounds picked up, in a box that goes
  where `face.anchor` and `face.at` say. `AmmoFace(nil)` gives it back.
- **`Glacier.HudMount(gui, x, y)`** (client): your HUD hung in front of the
  player as the engine's is, swinging after them as they look and leaning as
  they move. A frame over all of `gui` (a ScreenGui); put the panel in that
  instead, placed as it would be in the gui. `x`, `y`: where on the screen the
  panel is, -1 left or top to 1 right or bottom. `HudMotion.Layer(frame, 0.3)`
  makes a part of a panel stand off it.
- **`Glacier.HudDevice(options)`** (client): the device in the corner, frozen
  over as Zombies has it, a hologram as Multiplayer has it (`look = "holo"`) or the
  engine's own steel instrument (`look = "steel"`), with your mode's things on it.
  Below. Put none up and the instrument is there by itself, with the d-pad on it.
- **`Glacier.HudFont.New(parent, options)`** (client): a word in the HUD's own
  crystal lettering (`GlacierModules/HudFont` has the options; `Set`, `Write`,
  `Colour`, `Fade`).
- **`Glacier.MinimapMark(name, at, colour, letter)`** (client): a letter on
  the minimap at a point in the world, held at its edge when it is further
  off; the same name again moves it, `MinimapMark(name)` alone takes it off.
  Multiplayer's flags, sites and bomb are on it so. A fifth argument draws it
  otherwise: `{ image = "rbxassetid://...", size = 26, place = true }` is a
  picture of your own (greys take `colour`; white leaves it as drawn), `icon =
  "wallbuy"` one of the engine's (`GlacierModules/MapIcons`), and `place` makes
  it a place rather than an objective: not held at the edge, and faint while it
  is on another floor. Zombies' perks and wall buys are on it so
  (`Systems/Zombies/MapMarks`). `sv_minimap` is your
  mode's say in the minimap itself: `all`, `friends` or `off`. A HUD of your
  own at the top left keeps clear of it by the player's `GlacierMinimap`
  attribute: how many px down it ends (none: there is none).
- **`Glacier.CoverMenu(owner, on)`** (client): your own screen IN PLACE of
  the main menu. The menu keeps the input (the mouse is free and the game
  keys are off) but shows nothing of itself, and F1 leaves it alone.
  **`Glacier.OpenSettings()`** opens Options over your screen, and
  **`Glacier.SettingsOpen()`** says whether it is up. Draw your screen at a
  DisplayOrder under 50 so Options lands on top. The Zombies lobby does this.
- **`Glacier.ChatSystem(text, [players])`**: a grey line in chat, with ^
  codes ("^3Round 5^9 begins"), to everyone or to some. Never for text a
  player typed: that would skip Roblox's filter.
- **`Glacier.DefineNPC` / `Glacier.SpawnNPC`**: NPC kinds, see
  [NPC.md](NPC.md).
- **`Glacier.SpawnVehicle(name, cframe)` / `Glacier.RemoveVehicle(model)`**:
  put a vehicle down -- a VehicleDefs class or a model in
  `ReplicatedStorage.Vehicles` (`"Car"`) -- on the ground at `cframe`,
  facing its LookVector, and take it away (anyone in it is put out first).
  Dev_Baseplate's car spawner is a Behavior built on them.
- **`GlacierLoose`** (a boolean attribute on a folder in the workspace, or
  on one model): what's in it is loose -- rounds go through it and push it
  about, and movement never stands on it ([BULLETS.md](BULLETS.md), What it
  hits). Entropy Station's drops folder has it.

### Roblox's own chat, Respawn button, bodies and effects

Settings of the server's, for a game that would rather feel like any other on Roblox.
A mode sets them while it runs (`Glacier.Set("roblox_chat", true)`) and puts them back as
it stops; the console and Dev Tools can too. All take effect at once. Everything to do with
the body is `avi_`, and there is more of it than this: [AVATAR.md](AVATAR.md).

| Cvar | Default | |
|---|---|---|
| `roblox_chat` | 0 | 1: Roblox's own chat window, with bubbles over the bodies. Glacier's chat goes off by itself, whatever a player's `cl_chat` says; lines the game says (`Glacier.ChatSystem`) go into Roblox's window |
| `roblox_allowrespawn` | 0 | 1: the Respawn button in Roblox's menu (Esc) works: the player dies where they stand and your mode brings them back as it does anybody. 0: it is greyed out. Tycoon turns it on |
| `avi_r15` | 0 | 1: every body in the world is seen on R15, playing your R6 animations ([R15.md](R15.md)). `avi_r15_npcs 0` keeps NPCs R6. Tycoon turns it on |
| `avi_anims` | 0 | 1: on R15, players stand, walk, run, jump and swim with their own avatar's animations. Tycoon turns it on |
| `avi_animspeed` | 1 | how fast those play: 0.8 slower legs, 1.2 quicker ones |
| `avi_spawneffects` | 0 | 1: a player's own spawn effect (Roblox Plus) plays as they come in and come back; the place needs it on in Avatar Settings too |
| `sv_tutorial` | 1 | 0: a new player is not shown round the engine here ([below](#showing-a-new-player-round)) |
| `sv_blood` | 1 | 0: no blood in the game, on hits, walls or under bodies, and nobody loses a limb. Tycoon turns it off |

## Showing a new player round

Somebody's first time in, the engine shows them round, a card at a time at the top of the
screen: the main menu, the dial (with a ring round it, and what its four do in your pack),
what they carry, the camera where it zooms (and how to look round once zoomed out), running and crouching. Each says the key or
button it is on, for a keyboard, a controller or a phone. Doing it brings the next; a card
nobody answers goes by itself. Each comes once per player, ever, whichever game they first
meet it in (saved with their settings). Backspace, SKIP on a phone, or the main menu's SKIP
THE INTRODUCTION ends it; Settings has it all again (`cl_tutorial`).

Your pack's own cards come after the engine's (client):

```lua
Glacier.Tutorial("MyPack", {
	steps = {
		{ key = "sell", title = "THE BELT",       -- key: its name for good, so it is shown once
		  text = "Hold {+use} by the belt",       -- one line; {command} becomes its key or button
		  more = "What is on it is sold.",        -- small, under it
		  done = function(c) return c.used["+use"] end,    -- they did it: the next one
		  point = function() return myButton end },        -- a GuiObject to put a ring round
	},
	skip = { "run" },       -- of the engine's: menu, dial, hotbar, zoom, look, run; true: none of them
})
```

`Glacier.TutorialUp()` says whether one is on the screen, for hints of yours that should wait.
Everything a step can have is at the top of `GlacierModules/Tutorial`.

**What you carry**, along the bottom (README, The HUD), is a mode's to shape too:

| Cvar | Default | |
|---|---|---|
| `mp_slots`, `mp_slotrules` | 4, strict | how many slots there are; `free`: anything in any of them |
| `sv_hotbar` | 1 | 0: no slot bar and no wheel on a controller, for a mode with one thing in hand |
| `sv_hotbar_keep` | 0 | 1: the bar is always up, not only as you switch. Tycoon's |
| `mp_slots_toggle` | 0 | 1: a slot's own key again puts it away. Tycoon's |

It takes your pack's accent colour (`Glacier.FrontMenu`).

### The main menu, your way

What M (or F1) opens can be your game's: its name, its lines, its card, its colour and
pictures. In your pack's client module:

```lua
Glacier.FrontMenu("MyPack", {
	title = "ICEWORKS",                              -- or a function, asked each time it is drawn
	hide = { "class", "gunsmith", "cards", "barracks", "games" },
	lines = {
		{ text = "STORE", icon = "store", desc = "Passes, and what helps you along.",
		  shown = function() return Glacier.ShopCount() > 0 end,
		  press = function(theme) Glacier.OpenShop(theme) end },
		{ text = "GO HOME", icon = "home", press = function() goHome() Glacier.CloseMenu() end },
	},
	card = function() return { title = "Huzz", lines = { { "Cash", "$4,280" } }, bar = 0.4 } end,
	accent = Color3.fromRGB(110, 214, 255), backdrop = "world",
	skin = { sheet = 0, pieces = {}, slices = {} },
})
Glacier.RefreshMenu()                                    -- something on it has changed
Glacier.FrontMenu("MyPack", nil)                         -- as it was
```

- **`hide`**: the engine's lines by name: `class`, `gunsmith`, `cards`, `store`, `barracks`,
  `games` (every game there is; or one by its `Game`: `mp`, `zm`), `party`, `friends`, `packs`. RESUME, OPTIONS and QUIT are always there:
  nobody is shut in.
- **`lines`** stand over FRIENDS, or with `last = true` under it. `value` is written at a line's right
  end; it, `text`, `desc` and `shown` may be functions.
- **`sv_career 0`** (`Glacier.Set("sv_career", false)` while your mode runs) is for a game without
  ranks: no rank card, credits, STORE for guns or BARRACKS, and nothing earned.
- **`skin`** is one picture with pieces cut out of it: `row` and `row_on` (behind a line, and
  behind the chosen one), `card` (its frame), `logo` (in place of the title) and `icon_<name>`.
  `pieces.row = { x, y, w, h }`; `slices.row = { left, top, right, bottom, scale }` for one that is
  stretched without its edges being. With `sheet = 0`, or a piece that is not there, it is the
  engine's own look. FRIENDS and the store wear the same.

It is taken away with your mode: set it when the mode begins on a client, and nil when it
ends. Tycoon's is `Systems/Tycoon/Client` with its pictures in `Look`.

### The d-pad, your way

```lua
local pad = Glacier.DPad("MyPack", {
	left = { command = "mypack_home", label = "My Pack: Go Home", key = "z", icon = "home",
	         press = goHome, state = function() return { use = canGoHome() } end },
	down = { command = "mypack_drop", label = "My Pack: Put Down", key = "b", icon = "drop",
	         press = letGo, state = function() return { use = #load > 0, count = #load } end },
	show = function() return { have = #load, of = 10, name = "DEEP FROST" } end,
	look = { sheet = 0, pieces = {} },
})
pad.Set("down", { command = "drop" })                    -- that way does something else from now on
pad.Remove()
```

- **`up`, `down`, `left`, `right`**, any of them; one you leave out does what it did. `command` is a
  new one of yours (with `press`, and `release` if it is held), one of the engine's (`drop`,
  `thirdperson`), or anything a player could bind. Yours are in Settings > Controls under `label`,
  and have `key` on a keyboard.
- **A player's own binds are left alone.** A d-pad button they gave something else goes on doing
  that.
- **The instrument in the corner** shows them: `icon` is one of its own (`scores`, `person`,
  `drop`, `torch`, `inspect`, `classes`, `bomb`, `bag`, `spare`), a piece of your skin
  (`icon_<name>`), one of the engine's own sheet (`HudKit`: `book`, `lock`, `pin`...), an id, or a list of these, the first there is. `state` says whether it would do
  anything now (`use`), whether it is on (`on`), and a number by it (`count`).
- **`show`** puts your own count on it in place of a gun's rounds: `have`, `of`, `name`,
  `warn = "low"` or `"out"`, and `rounds`, a colour for each. **`middle`** is what stands over the
  compass: `{ icon, colour }`, or `{ till, long, colour }` to count down.
- **`look`** is the instrument in your own pictures: a sheet with the pieces of
  `assets/hud/steel.png` redrawn (`GlacierModules/SteelImages` lists them, Glacier-Tycoon's `tools/art/tycoon.py`
  draws the Tycoon's from the same shapes). What is not in `pieces` is where it is on that one.

### The shop

Game passes and products for Robux, sold through Roblox's own window. Put a module called `Shop`
beside your PackInfo that returns what there is:

```lua
return {
	{ key = "double", kind = "pass", id = 0, icon = "coin", name = "Double Cash",
	  desc = "Everything you sell is worth twice as much, for good." },
	{ key = "crate", kind = "product", id = 0, icon = "crate", name = "Crate of Ice",
	  desc = "Forty pieces of deep frost, at your hopper." },
}
```

A **pass** is bought once and theirs for good; a **product** as often as they like. Make each one on the
Creator Hub (your game > Monetization) and put its id here. At `id = 0` only the game's
developers see it, marked so, and it cannot be bought.

On the server, as your mode starts:

```lua
Glacier.DefineShop("MyPack", require(pack.Shop))
Glacier.OnBought("double", function(plr) ... end)               -- a pass: when it is theirs, and as they join with it
Glacier.OnBought("crate", function(plr) return give(plr) end)   -- a product: hand it over, and return true
if Glacier.HasPass(plr, "double") then ... end                  -- on a client too
```

- **`return true` only when they have it.** Anything else is "not now": Roblox asks again, here or on
  the next server they join, and they are never charged for nothing. What was handed over is written
  in the player's save with it, so it is given once.
- **On a client**: `Glacier.OpenShop(theme)` is the page, `Glacier.Buy("double")` goes straight to
  Roblox's window (a button in the world), `Glacier.ShopCount()` is how many things there are.
- **To try one**, as a developer: `shop_give double [player]`, and `shop_give double off`.
- **No luck.** Say what it is and what they get. An item with `random` is refused: paid
  random items are off limits for many of Roblox's players, and in some countries for all.
- `sv_career`'s STORE, where guns are bought for credits, is another thing: this one is a line
  you put on the menu yourself.

### The device in the corner, in your own mode

Ammo, d-pad, a ball of energy and a card pouch in one ([ZOMBIES.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/ZOMBIES.md), The
d-pad, shows what Zombies has on it). It draws the ammo, the gun's name and the
grenades by itself; the four plates, the ball and the pouch are yours. In your
pack's client module:

```lua
local d = G.HudDevice({ gui = myScreenGui, pouch = false })   -- nil until its pictures have ids
if d then
	d.On(true)                                    -- up, in place of the engine's ammo; false gives that back
	d.Plate("up", { icon = "rbxassetid://123", colour = d.ICE, count = "3", key = "Z" })
	d.Plate("down", { icon = "helmet" })          -- no colour: there, but dark
	d.Burn(Color3.fromRGB(255, 170, 40), 30, "Double XP")   -- the ball in that colour, its lights going out over 30 s
	d.Moved = function() myPanel.Position = UDim2.new(1, -d.Room.side, 1, -d.Room.up) end
end
```

- **`Plate(way, what)`**: `up`, `right`, `down`, `left`; `what` nil takes
  everything off it. `icon` is `card`, `mine`, `shield` or `case`, one of
  `HudImages`' pieces (`grenade`, `helmet`), or a white picture of your own.
  `flash = true` is for something just used or hit.
- **`Card({ id, image, offset, size, name, colour })`** stands a card in the
  pouch (`pouch = true`); nil takes it out.
- **`Flare(0.5)`** makes the ball flare up; it does so by itself with each shot.
- **`Room`** is what is clear of it for your own things in that corner, and
  `Moved` is called when that changes. `Layout()` sets it out again; `Destroy()`
  takes it down.
- What the d-pad does in your mode is `Glacier.Input.Overlay` (Zombies' `Pad`).

**The hologram** is the same with `look = "holo"`: thin light instead of ice, no
pouch and no ball (`GlacierModules/HudHolo`). Every line above works on it, so a
mode can change its mind.

```lua
local d = G.HudDevice({ gui = myScreenGui, look = "holo", colour = Color3.fromRGB(96, 226, 255) })
if d then
	d.On(true)
	d.Plate("up", { icon = "scores", colour = d.ICE, count = "2ND", key = "TAB" })
	d.Middle({ icon = "bomb", colour = Color3.fromRGB(255, 206, 92), pulse = true })
	d.Burn(d.BAD, 45)      -- 45 s in the middle, large, lights going out round it
end
```

- **`colour`** is what all of it is made in.
- **Its icons**: `scores`, `person`, `drop`, `classes`, `bomb`, the abilities by
  their keys (`GlacierModules/Abilities`), `HudImages`' pieces, your own white ones.
- **`Plate`** takes `strong = true` for one that is to stand out from those that
  merely have something to use. All four have room for a `count`.
- **`Middle(what)`** is what the ring has in it, nil for nothing.
- **`Jolt(0.5)`** breaks it up for a moment.
- The scale round it turns with the camera: its arrow is north.

Multiplayer's is `Systems/Multiplayer/Pad`.

**The instrument** is the same with `look = "steel"` (`GlacierModules/HudSteel`):
counters, rounds in a slot, label tape and a compass. All of the above works on it,
`colour` being its keys' lamps. `Middle(what)` stands over the compass, `Jolt(0.5)`
knocks it. Its icons: `scores`, `person`, `drop`, `torch`, `inspect`, `classes`,
`bomb`, `bag`, `spare`, `frag`, `smoke`, `HudImages`' pieces, your own white ones.
A mode that puts none up has it anyway (`Player/CoreDial`), its keys what the d-pad
does there: give your commands an `icon`, and `Input.Overlay` for the buttons.

## Only for some players

An attachment, a camo or a map can be for some players only, by UserId
(`ReplicatedStorage.GlacierModules.OnlyFor`, `Glacier.OnlyFor`). Nobody else sees it
listed, and the server refuses it to them as if it weren't there:

```lua
-- an attachment's or a camo's module
onlyFor = { 32358526, 1234 },     -- or "examples"
```

On a map's Model (or any Instance) it is the attribute `OnlyFor`:
`"32358526, 1234"`, or `"examples"`.

**"examples"** means the engine's own examples, the players in
`OnlyFor.EXAMPLES` (32358526). The engine's built-in camos and the
Zombies test map (Zombies_Depot) are marked that way. Players'
own content is open to everyone.

- **The gunsmith** (N and the console's `attach` / `camo` / `attachments`)
  lists only what is for you. The server refuses the rest, unless a game
  mode gives it (`Glacier.SetAttachments`, `Glacier.GunWith`). A gun that
  already has one keeps it, and others see it on your gun.
- **Maps:** the Packs page, the Zombies lobby and `maps` list only those
  that are for you, and `loadmap` refuses the rest. A game mode or the server
  loads one only while someone it is for is in the server. Zombies waits
  for the first player to join before it picks a map (autoloaded, it starts
  before anyone is there), then starts on the first map someone here may
  play, when the chosen one is no one's.
  A map with `OnlyFor` cannot be the start map (`mp_startmap`): nobody is in
  the server when it loads.
- Level-up banners and `weapon_xp` name only unlocks that are for you.
- In Studio, Play solo is you. A local server's test players (Player1,
  Player2) have made-up ids, so they see none of the examples.

## What install refuses

- **Scripts and LocalScripts** anywhere in a pack are deleted before
  anything is placed. A pack is content: its modules run when the engine
  requires them, and nothing runs just because it arrived.
- **Engine names.** A pack may replace a Model or Part at the
  `ReplicatedStorage` root, or anything another pack put there, but never
  the engine itself: a weapon called `Config` is skipped, with a warning
  telling you to rename it.
- Anything else at a pack's top level, or anything inside `Weapons` / `Items`
  that is not a module, a module's Model or a folder, is ignored with a
  warning.

`python tools/check_place.py` runs the same checks on the packs in
`src/ServerStorage/Packs/` before you ever press Play.

## Making a pack in Studio and publishing it

1. Build the pack as above, anywhere in the Explorer (ServerStorage is a good
   place, as it does not run).
2. Try it: drag it into `ServerStorage.Packs` and press Play. `pack_list` in
   the console shows what it installed; warnings in the output say what it
   skipped.
3. Right-click the pack, **Save to Roblox**, and note the asset ID.
4. Add the ID to `src/ServerScriptService/Glacier1/PackList.luau`, rebuild.

**Ownership.** `InsertService` only loads assets owned by the game's owner,
or by Roblox. A game owned by a group can load packs the group owns; a game
owned by you can load packs you own. Someone else's pack has to be in the
owner's inventory first (bought, or taken if it is free and copyable),
otherwise `pack_load` says it could not load the asset.

**Trust.** A pack's modules run on your server and on every client, with the
same powers as the engine. Install only packs you trust, and read the
modules of one you did not write. Stripping scripts stops a pack from doing
something just by arriving, not a module from doing something when it is
required.

## Dev Tools hooks

A pack can add its own sections to Glacier Dev Tools, on the **Hooks**
tab, with a `DevTools` ModuleScript at its root. The Zombies pack's is the
example: its Mystery Crate, Upgrader, power-ups and icons. Only packs in
the place show there, so the tab is what you have installed. **Add
DevTools** on the tab gives a pack one to start from.

```lua
-- ServerStorage.Packs.MyPack.DevTools
local state = { clicks = 0 }   -- kept while the tab redraws

return {
	Title = "My pack",          -- optional: the pack's name otherwise
	Render = function(body, ctx)
		local UI = ctx.UI
		local sec = UI.Section(body, "My pack: tools", true)
		UI.Button(UI.Row(sec), "Click me", function()
			state.clicks = state.clicks + 1
			ctx.setStatus(("Clicked %d times"):format(state.clicks))
			ctx.rebuild()
		end, { width = 110 })
	end,
}
```

`ctx` has `pack` (the pack's root), `module` (its DevTools module),
`plugin`, `setStatus(text, isError)`, `rebuild()` (draw the tab again) and
Dev Tools' kits: `UI` (sections, rows, labels, buttons, text boxes,
swatches, a colour picker), `History` (`History.Record(name, fn)`: one
Ctrl+Z), `Registry` (the packs' tags and definitions), `Maps` (the map
being edited), `ScenePreview` (the preview in the 3D view's corner;
use the owner `"hooks"`) and `SoundWriter` (`SoundWriter.Preview(id,
onResult, volume)` plays a sound id in Studio). Modules inside DevTools come along
(`require(script.LootSource)`).

Dev Tools runs a copy of it, and requires it again only when its code (or
a module inside it) changes, so module-level state survives the redraw
after each click. **Reload hooks** runs every one afresh. It runs in Studio
with the plugin's rights, so the same trust applies as to the rest of a
pack. The game never runs it: PackServer leaves it in the pack, on the
server, and sends it to nobody. Write it in plain Lua 5.1 (no `+=`), as the
plugin is, so `tools/check_place.py` can check it.

## Writing code

Dev Tools' **Code** tab, and the script editor while it is installed, help
with the engine's names. They read the engine's own source in the place
(`ReplicatedStorage.Glacier`, `Config`, `SoundKeys`, `RegionFields`,
`MapTags`) and every pack in `ServerStorage.Packs`, so they match whichever
version of the engine and which packs are there.

- **Autocomplete** in the script editor. After `G.`, `Glacier.` or
  `ctx.Glacier.`: every facade function, with the comment above it in the
  engine and whether it is server or client only. After `ctx.`: what ctx
  carries in this kind of module (a Behavior, a Trigger's Behavior, a
  System). After `Config.`: cvars. Inside the quotes of `On("`,
  `SoundKeyAt("`, `GetAttribute("` / `SetAttribute("`, `HasTag(x, "` /
  `GetTagged("`, `Config.Set("` / `G.Get("`, `GiveWeapon(p, "` /
  `DropItem("` / `CountItem(p, "`, `SpawnNPC("`, `PowerOn("` / `SetPower("`:
  signals, sound keys, attributes, tags, cvars, items, NPC kinds and the
  map's power grids. On a new line in a Behavior's `server` or `client`
  table, or a System's: its hooks, as functions with a comment saying what
  ctx has. Turn it off on the Code tab.
- **Warnings**, in Script Analysis as you type where Studio lets a plugin
  add them, and on the Code tab's **Check code** always: a facade function
  that does not exist (`G.SpawnNpc` -- did you mean `SpawnNPC`?), a signal
  nobody fires, a sound key not in SoundKeys, a cvar nobody defines (a
  pack's own `Config.Define` counts), a hook the engine never calls
  (`OnUsed`, or `OnEnter` in a prop's Behavior), a System's lowercase
  `server`. Only your code: packs, maps and anything outside the engine's
  folders.
- **Snippets**: power, doors, usable things, triggers, saves, NPCs, sound
  and time, console commands and cvars, whole Behaviors and Systems.
  **Insert** puts one at the cursor, written with the name the script
  already calls the engine by; **New on selection** makes a whole module
  the selected thing's Behavior, or a System in the selected pack.
- **Reference**: every facade function, signal, cvar, sound key, tag,
  attribute, item, NPC kind and power grid, searchable, each with its
  description. Click one to insert it.

## Publishing a pack

A pack in the repo is built into the place; a pack on Roblox is loaded by
asset ID when a server starts, and can be updated on its own -- overwrite
the asset and every new server has the new version, with no place
publish. To move a repo pack onto Roblox:

1. **Build it**: `python3 ../Glacier/tools/build_packs.py .` in the pack's own
   folder writes `build/packs/<Name>.rbxm` there (`python3 tools/build_packs.py MyPack`
   for one in Glacier's `src/ServerStorage/Packs/` or `packs/`).
2. **Upload it**: in Studio, File > Insert from File, pick the `.rbxm`
   (a Folder named for the pack arrives), right-click it > **Save to
   Roblox** as a Model owned by the game's owner (the account or group --
   InsertService only loads those). Copy its asset ID, then delete the
   inserted copy.
3. **List it**: in `Glacier1/PackList.luau`, at the top for every place,
   or under `places[<PlaceId>]` for one place (an Entropy Station place
   and a Zombies place from the same engine).
4. **Take it out of the place**: move its folder from
   `src/ServerStorage/Packs/` to `packs/` (not built into the place;
   `build_packs.py` still builds it from there).

**Updating it** later: edit it in `packs/`, build, insert, Save to Roblox
choosing the **same asset** to overwrite. To try your edits before
uploading, put the folder in `ServerStorage.Packs` in Studio (Dev Tools'
Packs tab can import a listed pack for you): a local copy with the same
name stands in for the listed one, so what plays is your copy.

A listed pack always installs; `Enabled = false` in PackInfo holds back
only a repo pack. `pack_load <id>` loads one into a running server.

## Packs in the repo

`src/ServerStorage/Packs/<Name>/` is a pack in the same shape, built by Rojo.
A world model is a `.rbxm` beside its module, saved from Studio (right-click
the Model, Save to File):

```
src/ServerStorage/Packs/MyPack/
  PackInfo.luau
  Weapons/
    m16.luau             the module
    m16.rbxm             its Model
```

## Packs in repositories of their own

Enfrosted (Zombies and Multiplayer, in Glacier-Enfrosted), Tycoon and Entropy Station are not in
Glacier's repository: each has its own, in a folder **beside** Glacier's. Inside, everything is where it would be in Glacier
(`src/ServerStorage/Packs/<Name>`, `docs`, `tools`, `art`, `assets`), so the two can be laid on top
of each other.

- **Its `default.project.json`** is Glacier's with the pack in, both read from where they are
  (`../Glacier/src/...`). `rojo serve` there is Glacier and that game, live, and a change to
  either shows.
- **`all.project.json` and `online.project.json`**, in Glacier, are Glacier with all of them, and
  with Enfrosted alone. For another choice:
  `python3 tools/packs.py project mine.project.json ../Glacier-Enfrosted ../Glacier-Tycoon`.
- **When Glacier's own `default.project.json` changes**, the others have to follow:
  `python3 tools/packs.py refresh all.project.json ../Glacier-Tycoon/default.project.json`. The
  checks say so if you forget.
- **Checking**: `python3 ../Glacier/tools/packs.py check .` in the pack's folder builds the game and
  runs Glacier's tests and the pack's on the two together. GitHub does it for every push to the
  pack, with Glacier as it is that day. A push to Glacier checks Glacier alone, so after a
  change that packs could notice: `python3 tools/packs.py check ../Glacier-*`.
- **Something new in Glacier that a pack is to use**: push Glacier first (its middle number up, in
  `GlacierModules/Version`), then the pack, with that number as its `Glacier`.
- **A new one**: a folder beside Glacier with `src/ServerStorage/Packs/MyPack/PackInfo.luau` in it, then
  `python3 tools/packs.py setup ../My-Pack` gives it the project, the GitHub check and the rest.
- **A tool that wants both** (one that draws a pack's screen, say) runs in a folder made of the two:
  `python3 tools/packs.py join ../joined ../Glacier-Enfrosted`.

## When things happen

Repo packs install as the server boots, without waiting on anything.
PackList packs load over the network right after, and `Registry.Packs.Ready`
turns true when every listed pack has been tried. The gamemode start and the
start-map load wait for it (up to about 20 seconds), so a loadout or a start
map that comes from a Roblox pack is there when it is first wanted. Clients
pick up items whenever they arrive: `ItemRegistry` watches the folders.

Glacier Dev Tools (the Studio plugin, README) makes all of this from
templates -- a pack, its items, weapons, systems and maps -- and its Check
tab runs the install's rules before you press Play. Its Maps tab opens a
pack's maps as well as the place's, and Close puts them back in the pack.
