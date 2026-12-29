# NPCs

Characters the server runs (`src/ServerScriptService/Glacier1/NPCServer.server.luau`).
A pack or a gamemode **defines** a kind of NPC: what it looks like, what it
carries, how it notices you and how it fights. The engine spawns, moves, aims,
shoots, swings and buries them.

```lua
Glacier.DefineNPC("soldier", {
    weapons = { "USP", "M4A1", "Glock" },   -- one at random per spawn
    senses = "sight", fov = 110, hearing = 12,
    roam = 35, leash = 90,
})
Glacier.DefineNPC("zed", {
    senses = "omniscient",
    melee = { damage = 34, range = 3.2, cooldown = 1.1 },
    runSpeed = { 8, 18 },
})
local model, npc = Glacier.SpawnNPC("soldier", cframeAtFeet, { roam = 50 })
```

## Console

| Command | |
| --- | --- |
| `npc_create <kind> [count] [roam]` | spawn in front of you; `roam` overrides how far they patrol (cheat) |
| `npc_list` | the kinds, and every one alive with its state and target |
| `npc_pads` | the jump pads as NPCs' routes know them, and who is taking which |
| `npc_kill [kind]` | kill every NPC, or every one of a kind (cheat) |
| `npc_clear` | remove every NPC, living or dead (cheat) |
| `ai_disable 1` | freeze every NPC (cheat) |
| `ai_ignoreplayers 1` | NPCs do not see players (cheat) |
| `sv_npc_max` | how many may be alive at once (32) |
| `sv_npc_corpsetime` | seconds a body lies (15) |
| `npc_spawners` | the map's spawners: kind, how many live and dead, awake or asleep |
| `npc_spawners_reset` | put away every spawner's NPCs and forget its dead (cheat) |
| `sv_npc_spawners 0` | spawners spawn nothing |
| `sv_damagelog 1` | every hit a player takes is printed in their console: how much, where, and from whom (a player, an NPC with its weapon, or the world) |

## Spawners on a map

Tag a part `NPCSpawner` (Dev Tools, Tag tab) and set its attributes; the
editor has a dropdown for each choice and help for every field. When a
living player comes within `ActivateRange`, it spawns `Count` of `Kind` on
the ground under the part (spread over its footprint, or `SpreadRadius`),
facing the part's front: the arrow Dev Tools draws. The part is hidden when
the map loads.

**Out of sight.** With `SpawnUnseen` (on by default) it waits for a moment
nobody could see it happen: no player with a clear line from their eyes to
the spot and the spot in front of them (windows are looked through). It
tries a few spots each time. After `UnseenTimeout` seconds (10) it spawns
anyway; 0 waits for ever. It never spawns within `MinPlayerDistance` (12) of
a player.

**When one dies** (`Respawn`): its place is free at once. `Count` is the
most it has alive, and the dead never count towards it. What fills the place:

| | |
|---|---|
| `timer` | the dead trickle back: each one `RespawnTime` after it died, and never sooner than `RespawnTime` after the one before it. Kill four and they return one at a time. They spawn only while someone is near, but time away counts: come back after a long while and they are all there |
| `reactivate` | the dead come back on the next visit, once everyone has left and someone returns |
| `never` | the dead stay dead until the map reloads (or `npc_spawners_reset`) |

**When everyone leaves** (`DespawnAway`, on): with no player within
`DespawnRange` (0: `ActivateRange` + 40) of the spawner *or of any of its
NPCs* for `DespawnDelay` seconds (20), they are put away. They are not
killed, so there are no drops, and they come back, full count, on the next
visit. An NPC still chasing someone far from home is never put away. The
spawner stays awake until nobody is within `DespawnRange`.

The rest: `Weapon` (a class for each, instead of the kind's pick), `Team`,
`Roam` (-1 for the kind's own) and `Leash` (0 for the kind's own), and
`Enabled` (false: it spawns nothing; a script can switch it). Every
attribute is read live, so changes apply while the game runs. Spawned NPCs
carry the attribute `SpawnedBy`, the spawner's name.

**A fight that runs by itself** (an arena to watch). Three switches, all
off by default:

| | |
|---|---|
| `AlwaysOn` | awake whether anyone is near or not, and never put away. Use `Respawn` timer |
| `IgnorePlayers` | its NPCs never fight players, not even one who shoots them; only the NPCs they hunt |
| `Drops` | false: its NPCs leave nothing when they die (the kind's `onDeath`, guns and loot, is not run), so an endless fight does not bury the floor |

Dev_Baseplate's arena is built from these (below).

### The arena (Dev_Baseplate)

East of the shooting range, a walled yard where soldiers and zeds fight
without end -- once you lower the divider (below). They are Entropy
Station's kinds, so load that pack first:
`pack_load entropy`, or tick **Autoload** on Entropy_Station in Dev Tools'
Packs tab.

- **Soldiers:** `SoldierCamp`, at the west end, keeps 5 soldiers.
- **Zeds:** `ZedPit`, at the east end, keeps 10 zeds.
- **Respawning:** the dead come back one at a time, a soldier every 6
  seconds and a zed every 3, for as long as the server runs.
- **Cover:** a concrete column in the middle, four concrete blocks, and two
  plank barricades. Rifles shoot through the planks but not the concrete.
- **Walls:** 2 studs of concrete, 10 high, so no round gets out.
- **Watching:** from the stand outside the west wall (stairs up its west
  side). Nobody in the arena fights you. Jump in if you like; the ladder
  inside the west wall brings you back out.
- **The divider:** a concrete wall down the middle, up when the map loads,
  so the two camps cannot see each other and stay quiet. The switch on the
  stand's parapet (`Press E to lower Arena divider`) drops it and the fight starts;
  press it again to raise it. Green is up, red is down. Its `Up` attribute
  sets how it starts.

The numbers are the spawners' attributes: change `Count` and
`RespawnTime` to tip the balance.

From code, `Glacier.SpawnNPC` still places one anywhere.

## Dressing a kind (Dev Tools: NPCs)

The **NPCs** tab lists every kind of NPC there is. It finds them in three
places:

- the code that defines them (`DefineNPC("soldier", ...)` in any script or
  module, so a pack you insert with the pack loader shows its kinds);
- settings already made;
- the `Kind` of every `NPCSpawner`.

Click a kind to drop it down. Each field is a box. Empty means the kind's
own value, shown greyed where its code writes it out. Click into a box and
its help pops up on the 3D view. Changes apply to every NPC of that kind
that spawns afterwards.

| Group | Fields |
|---|---|
| **Look** | display name; a body model of its own (Rig: below); a user's whole avatar (their user id); shirt, pants, T-shirt, face, hair (asset ids); a face picture of your own and glowing eyes (below); accessories (all worn); skin colour (a palette of skin tones to click, and **Pick a colour...** for any other: drag on the square and the hue bar, or type `#rrggbb`, then **Add**) |
| **Targets** | switches for **players** and for each faction (`human`, `zombie`, any other a kind names, and `all`: every NPC not of its own faction); its own faction; a friendly team |
| **Fighting** | health, armour, weapons (`none`: unarmed, it fights with its fists), accuracy (degrees of aim error), reaction, headshot chance, strength (gun damage times this; melee damage) |
| **Moving** | walk, run and sprint speed, sight, hearing, roam, leash |
| **Mind** | its behaviour; for a kind with no code, the kind it is made from |

**Variety.** Where a look field holds several (`"111, 222, 333"` for three
shirts, or several skin colours clicked on), each NPC gets one at random.
Accessories are all worn. Click a chosen colour to take it off again.

**The buttons:**

- **Preview** stands one in the viewport, wearing the look. Press it again
  for another random pick. Previews are not saved with the place; **Clear
  previews** removes them.
- **Take look**: select a character dressed from the catalog (a rig
  loaded with your avatar, say), and its clothes, hair, hats and skin come
  over. Clothes put on by hand, as a Shirt with an image, cannot be read
  back: paste their catalog ids.
- **Reset** gives the kind its own values back.
- **Export** saves the kind's settings to a file.
- **Spawners** selects the spawners that use the kind.
- **Its code** opens the definition.

**Where settings live.** A Configuration named after the kind, its
settings as attributes (the list is `ReplicatedStorage.GlacierModules.NPCKindFields`):

- **in the pack that defines it**: `<Pack>/NPCs/<kind>`. These travel with
  the pack and are installed with it, into `ServerStorage.NPCKinds`.
- **otherwise in the place**: `ServerStorage.NPCKinds/<kind>`. Where both
  exist, the place's own win.

For a pack in the repo, **Export** the settings into the pack's folder
(`src/ServerStorage/Packs/<Pack>/NPCs/<kind>.rbxmx`), or a rebuild loses
them.

**A face of your own, and glowing eyes.** Face takes a face from the
catalog; **Face picture** takes any image you have uploaded, clear where the
skin should show. **Glowing eyes** lights its eyes in a colour (a palette to
click), and they shine in the dark, where a picture can't. They go out when
it dies. In code: `look = { picture = { 123 }, eyes = { "#ff961e" } }`. The
glow sits where the eyes of the zombies' faces are (`NPCLook.EYES`: 0.145 of
the picture out from its middle, 0.10 up), so draw yours there.

Those faces are `assets/faces` (`tools/make_face_textures.py` draws them;
`--examples DIR` shows them on a head by day and in the dark). Upload them
and paste their ids into `GlacierModules/FaceImages`. At 0 the face is the
usual one; the eyes glow all the same.

**Keep blood and wounds out of a face you upload.** Roblox checks every
picture and takes gore down, with a warning on your account. The script
refuses to write one with red in it anywhere but the glow of the eyes.

**How it looks in game.** The look is put on the way a player's avatar is,
as a HumanoidDescription applied on the server (`ReplicatedStorage.GlacierModules.NPCLook`),
so everyone sees the same. It goes on a moment after the NPC appears,
because the catalog is asked first. Spawners wait until nobody is looking
anyway.

## The body

**The same body a player has.** It gets the hull and the Puppet the
lifecycle builds for every player (`Lifecycle.BuildBody`), from the same
templates, with Health on the puppet -- unless its kind has a body model of
its own (A body of its own, below). It bleeds as a player does (blood on
the wall behind a hit, a pool where it falls: Player/Gore): set
`BloodColor` (a Color3) on its puppet for another colour -- a zed's green --
or `NoBlood` true for none (a robot). A gun goes in its hand the way a
player's is held. Nothing is posed, and nothing is dressed on it unless its
kind has a look (above).

- **Movement:** the server carries the hull the way a player's movement
  carries theirs. It slides along walls, steps up anything under 2.2 studs,
  and stands on the highest ground under any of its footprint, as a player's
  box does. So it goes up a step as soon as its leading edge reaches it, and
  stays on a ledge until all of it is off. It stays on the floor down slopes, falls with `sv_gravity` off an edge, and
  jumps with `sv_jump_impulse`. A jump is a running one, at its pace towards
  where it is going. **In the air it air-steps as a player does**
  (`mv_airStep`, `mv_airStepHeight`): anything less than 1.63 studs under
  its feet is no wall, and it steps onto it the moment any of it is over it,
  rising or falling. So a box it can just jump onto, it gets onto, rather
  than catching it with its legs and sliding back off. Pressing into a face
  in the air does not cost it its pace. The puppet rides a hip's height
  above the feet.
- **Collision:** the hull is the player's (2 × 5 × 2) and is held out of
  walls by the player's own collision code (`ReplicatedStorage.GlacierModules.HullCollision`,
  shared with `Player/Physics`). That code tests the real shape of wedges and
  meshes and pushes the hull out of anything it ends up inside, so a wall that
  stops a player stops an NPC too. Meshes in the map are only met where they are
  tagged `WalkMesh` (Dev Tools, *Walk on mesh*; README, *What players walk on*).
- **Animation:** the server sends each NPC's state to clients (`NPCSync`):
  root, look pitch, animation state (Idle / Walk / Sprint / Jump / Fall) and
  speed. That is what a player's client sends for its own body. What it is
  holding is on the body itself (its `NPCWeapon` attribute). These messages are
  unreliable ones, and Roblox drops one of those whole when it is over 1,000
  bytes, so they are filled by weight (`GlacierModules.NPCPacket`): anything
  added to them has to stay small, or every NPC in the message stands still on
  every screen.
  Every client draws NPCs with the code that draws other players: the same
  interpolation, the same animation set, the same arms-only weapon pose and
  the same aim with the look pitch. Reload, melee and death come as
  one-shots (`NPCAnim`).
- **Hitboxes:** shots hit an NPC by its hit boxes. They are rewound to the
  moment the shooter's screen was drawing NPCs (sent with each shot), not
  the moment they fired, so a running NPC is hit where it was seen. The
  server holds NPC boxes in the rest pose, but clients draw NPCs walking
  with the gun up. So the shooter's client also says which part its own ray
  met and where. The server counts that hit only if:
  - the point is on the server's own ray for that shot,
  - nothing is in front of it,
  - it is within reach of that NPC's body where it stood when seen,
  - and it is near the part claimed. Otherwise it counts as the nearest
    part, so a "head" claim on a shin counts as a leg.

### Animations

An NPC plays the **players' animations** unless its kind swaps one by asset
id:

```lua
animations = {
    Walk = "rbxassetid://...",   -- any of Idle, Walk, Sprint, Jump, Fall
    Melee = "rbxassetid://...",  -- played on each melee blow
    Death = "rbxassetid://...",  -- on death, only for a client with ragdolls off
}
```

They are carried on the puppet as `Anim_<Name>` attributes, and each client
builds the body's set from the players' with these in their place. Every
body -- player or NPC -- falls as a **ragdoll** when it dies (README,
Ragdolls): from the pose it was in, at the speed it was moving, pushed by
what killed it. A client with `avi_ragdolls 0` plays the `Death` animation
instead (`AnimDefs.PUPPET`, or the kind's `animations.Death`), held on its
last frame. Players have no melee animation, so without a swap a blow just
lands.

## A body of its own (Dev Tools: Make a kind from a model)

A kind can wear a **character model of your own** instead of the players'
body: a brute, a skeleton, a robot. Everything else about the body stays
the engine's (moving, routes, climbing, swimming, hit boxes, guns in hand,
gore, ragdolls, every screen drawing it), so the model has to be built the
way the players' body is: **R6-shaped**.

- Seven parts, by these names, at the top of the model: `HumanoidRootPart`,
  `Torso`, `Head`, `Left Arm`, `Right Arm`, `Left Leg`, `Right Leg`. Any size,
  any shape, meshes or parts. These are the parts that move.
- Six Motor6Ds: `RootJoint` (in the root, to the Torso), and `Neck`,
  `Right Shoulder`, `Left Shoulder`, `Right Hip`, `Left Hip` (in the Torso).
- A Humanoid, and a `RightGripAttachment` in the Right Arm (where a gun is
  held).
- Anything else on it (horns, armour plates, a tail) is welded to one of the
  seven.

An R15 body (UpperTorso, LowerTorso...) can't be used this way: the engine
animates R6 bodies. It plays the players' animations, or the kind's own
(`animations`, above). For anything else -- four legs, a tail, no legs at
all -- pick **Any shape** (below).

**In Dev Tools**, at the top of the NPCs tab, **Make a kind from a model**:

1. Select your model in the Explorer and press **Check selected**. It lists
   what is missing. *needs* stops it; *to fix* is made for you.
2. **Name a part**: select one of its parts and press what it is (Head,
   Torso, Left Arm...). It is renamed, and moved to the top of the model if
   it was deeper. One already called that is renamed "Head (old)" and welded
   on as an extra.
3. **Put it right** makes what is missing: the Humanoid, an invisible root
   where the Torso is, the joints, the grip, the welds. **Every part stays
   where it is**: the joints are fitted to the pose it stands in, so stand it
   upright, arms down, before you do. It faces the way its Torso's front
   face does.
4. Give the kind a **name**, pick what it **starts as** (a kind a script
   defines: zed, soldier, the Zombies pack's zombie...) and where it **goes**
   (a pack, or this place), then **Make the kind**.

That makes three things, and opens the last:

| | In a pack | In this place |
|---|---|---|
| its body: a put-right copy of your model | `<Pack>/NPCs/Rigs/<name>` | `ServerStorage.NPCRigs/<name>` |
| its settings: `BaseKind`, `Rig`, `Behavior` | `<Pack>/NPCs/<name>` | `ServerStorage.NPCKinds/<name>` |
| a sample behaviour | `<Pack>/Behaviors/<name>` | `ServerStorage.NPCBehaviors/<name>` |

Your model is left as it was; scripts in it are not copied (a body runs no
code: the engine moves it). The kind is listed below with the rest, made
from its base kind, and **Preview** stands its body in the viewport; **Its
body** selects the copy. Spawn one in a test with `npc_create <name>`, or put
its name in an `NPCSpawner`'s Kind. For a pack in the repo, export the three
into the pack's folders, or a rebuild loses them.

**The sample behaviour** does something you can see straight away, on top
of how its base kind fights: it stops and roars (`zombie_growl`, if the
Zombies pack is in) the first time it spots someone, charges straight at
them now and then when they're close, gets faster when badly hurt, and walks
back to where it came in after a while seeing no one. The numbers are at the
top. Change it, cut it down, or start again (Behaviours, below).

**A kind made with no code.** A Configuration in `ServerStorage.NPCKinds` that
no script's `DefineNPC` names, with `BaseKind` set to one that is, is a kind
of its own: a copy of that kind under its name, its settings laid over as
ever. It keeps the base kind's behaviour unless it has its own (its
Behaviour setting, or a module named after it). The **Made from** box under
Mind sets it.

### Any shape: a dog, a spider, a monster

Pick **Any shape** under Shape (it sets `BodyShape = "Free"` on the model)
and nothing about its parts is fixed: four legs, six, a tail, wings, one
blob. The engine still moves it, plans its routes, gives it senses and a
behaviour, and hits it where it was seen. What is different:

- **It moves only by its own animations.** Nothing of the players' is played
  on it. They live in an `Animations` folder in the model, named for what
  they are:

  | Name | Played |
  |---|---|
  | `Idle`, `Walk`, `Run` | standing, walking, chasing (looped). One it lacks borrows the nearest: Run from Walk, Walk from Run |
  | `Jump`, `Fall` | taking off, in the air |
  | `Swim` | in deep water (else Walk) |
  | `Attack` | each blow it strikes |
  | `Hurt` | a flinch, when a behaviour plays it (the sample does) |
  | `Death` | dying, held on its last frame. None: it tips onto its side |
  | anything else (`Roar`, `Pounce`...) | when its behaviour says: `ai:Play("Roar")` |

  Each is an **Animation** (a published id) or a **KeyframeSequence** (an
  Animation Editor save). A KeyframeSequence plays as it is in a test: each
  screen registers it for itself. That is for testing; publish each from the
  Animation Editor for a live game and paste its id in.
- **It fights with its blows**, never a gun (it has no hand). Made from a
  kind that shoots, it gets a plain blow reaching as far as its size does.
- **It is hit where you say.** Every part is a hit box, in its rest pose.
  Each part's `HitGroup`: `head` (counts four times, as a headshot),
  untagged or `chest` (the body), `leg` (a limb, three quarters), `none` (not
  hit at all: shots go through it -- hair, a cape, a glow). A weapon's own
  limb-by-limb damage reads them as the head, torso and a leg.
- **No R6 extras**: no ragdoll, no limbs blown off, no aim pose or window
  climb pose, no crawling. Blood, death sounds and the body lying where it
  fell are as ever.
- Its hull is its own box: as tall as it stands, and about as wide as it is
  on average (it turns as it walks), 2 to 6 studs.

**In Dev Tools**, with Any shape picked, the section gives you:

1. **Put it right**: a Humanoid (it plays the animations), and a
   HumanoidRootPart in its middle facing the way the model does. Parts that
   hang off nothing are welded to the nearest part that does.
2. **Front**: the blue arrow on the 3D view is the way it faces and walks.
   **Turn it** turns its root a quarter; the rest stays put.
3. **Joints**: the parts that move need joints for the Animation Editor to
   turn. Select the part they hang from (its body, a hip) and press **Hang
   from it**. Then select the parts that move from it (legs, a tail, its
   head) and press **Join**. Each gets a Motor6D at its face nearest that
   part, so a leg turns at its top and a tail at its base. Build it up the
   chain: legs from the body, paws from the legs. Joining a part takes off
   the weld Put it right gave it.
4. **Where it is hit**: select parts and press **Head**, **Body**, **Limb**
   or **Not hit**.
5. **Animations**: open the Animation Editor on the model, make each one and
   save it under its name (Idle, Walk, Attack...). Then **Take the editor's
   saves**: copies of what it saved for this model
   (`ServerStorage.RBX_ANIMSAVES.<model name>`) go into its Animations
   folder. Each row shows what it has; paste a published id into a row's box
   for the live game (`none` takes it out).
   (One made for R15 does nothing to a person-shaped NPC: Dev Tools' **Anims**
   tab makes an R6 one from it, see [R15.md](R15.md).)
6. **Make the kind**, as for a person-shaped one. Make its animations
   *before*: the kind's body is a copy, and the editor saves under the
   model's own name.

**In game:**

- The body is built from the model in `ServerStorage.NPCRigs` that the
  kind's `Rig` setting (or its definition's `rig`) names. A pack's
  `NPCs/Rigs` folder is installed there; the place's own of a name wins.
- Missing only what **Put it right** makes, it is built from a put-right copy
  (made once). Not R6-shaped at all, it is warned about once in the output
  and the kind gets the players' body.
- Its look settings (clothes, avatar) are **not** put on it: the model is its
  look.
- A body a good deal taller, shorter or wider than a player's gets a hull its
  size (up to 14 studs tall and 6 wide), so it fits under what it fits under,
  and its routes are planned for that height and width.

## Senses

**`senses = "sight"`** (soldiers). It sees only **ahead**: a cone `fov`
degrees wide, out to `sight` studs (60% of that against a crouched player),
never through walls. It does not see you at once. **Awareness** of each
player fills while they are in view. It fills faster the closer they are,
the nearer the middle of the view, and the more they move, and it drains
while they are not in view.

- Full awareness is **spotted**.
- Over a third is **suspicious**: it turns to look, then walks over.
- Bumping into it is always noticed.

It **hears footsteps only close**. `hearing` is the radius for a running
player. Walking (the walk key) cuts it to 40%, crouching to 25%, standing
still to nothing, and sprinting raises it to 150%. A wall muffles it. A heard
step makes it turn to the sound, and once it has turned it can see. So
crouch or walk up behind one and it will not know you are there.
**Gunfire** carries `gunHearing` studs and brings it to look. Being shot
always tells it where from.

**`senses = "omniscient"`** (zeds). It always knows where the closest living
player is, through any wall, and goes for them. Closest by the way there: with
more than one to go for, it weighs how far each is to walk to (or to go over
the jump pads), and one it has no way to comes last (`Glacier1/NPCWays`; a few
routes at a time, shared by those close together, and none with only one
target).

**See-through.** A part tagged `SeeThrough` (glass, bars, a barricade's
window -- Zombies tags its windows) is no wall to the eye: NPCs see past
it, though they still can't walk through it. (Their rounds pass whatever
has the `PlayerClip` attribute or no collision.)

## Where it goes

It **roams** within `roam` studs of where it was spawned; `roam = 0` stands
guard at its post. Out of a fight it strays no further than `leash` studs
from there (looking into a noise included). **In a fight the leash is off**:
attacking, chasing, searching and running for cover take it wherever the
fight goes. Once it is back to its rounds it walks home. After losing a
target it searches where they were last seen for `memory` seconds.

### The navigator

- **Straight when it can.** In the open (clear at knee and chest height,
  floor all the way, no big climb) it walks straight at the goal, which is
  smoother and more responsive than waypoints.
- **PathfindingService otherwise**, with cost avoidance: water costs more, a
  PathfindingModifier labelled `Danger` costs a lot, and `DangerZone` is never
  crossed. Death barriers that kill NPCs are given that one themselves, and no
  straight walk crosses them either. Partial routes are used when the goal itself cannot be reached.
- **Round poles, not into them** (`Glacier1/SlipRound`). On its way anywhere an
  NPC feels ahead with its whole body, about two thirds of a second's walk (5
  to 12 studs), and anything narrow standing there (a pole, a lamp post, a
  tree, a pillar, a crate, the edge of a doorway) it bends its way round
  without slowing. Each goes by the side nearer to it and keeps to that one,
  and of those coming dead at the middle half go left and half right, so a
  horde parts round a pole and closes up behind it. It never bends off a
  ledge, over a death barrier or into water it can't cross. A wall, or a
  fence no gap in which it fits, is no pole: it asks for a route at once.
- **Corner cutting.** A later waypoint in plain reach is gone to directly, so
  it cuts corners like a person instead of touching every point.
- **Re-routing.** When something moves into the route (`Path.Blocked`), or the
  target has moved far from the route's end, it routes again.
- **Links.** A PathfindingLink labelled `Jump` is jumped. Any other label (a
  ladder, a vault, a drop) is climbed or glided along to its far end. Place
  them in a map to teach NPCs a shortcut, a short one: Roblox doesn't seem to
  use a link whose ends are far apart.
- **Jump pads** (README's; `Glacier1/PadRoutes`). The server works out which
  parts of the map can be walked between and which pads lead from one to
  another, again whenever a door opens, so an NPC after you over the pads
  takes the quickest chain of them. It stands on the pad, is thrown, and goes
  on from where it lands. One that is only walking across a pad isn't thrown
  (`Who = NPCs` throws every one). While you're in the air off a pad they head
  for where you will land. A script that opens or shuts a way calls
  `Registry.NPC.RoutesChanged()`. `npc_pads` lists what it worked out.
- **Slopes** are walked straight up or down when nothing is in the way, not
  only along a route.
- **Drops** (`drops`). After somebody below, over a ledge or a rail and down,
  when that is a good deal shorter than the way round and the ground there is
  clear: right under the edge, or up to 4 studs out from it when something
  lies there. One stood lost on top of a crate steps off that too.
- **Unsticking**, in stages: along the wall it caught a corner of, up onto
  something low (4 studs) or over a rail, a hop, then a fresh route, then a
  step aside.
- **Crowds.** NPCs pass through each other the way players do, and route
  through players' stale server-side hulls. Melee NPCs close on their own
  spot round the target, so a horde surrounds you rather than queueing.
- **Bodies are no walls.** The route planner goes through what an NPC's feet
  go through: every NPC's body (alive, and dead until it is buried), every
  player's hull and the body on it, and what lies on the floor
  (`WeaponDrops`, a pack's `GlacierLoose` folders). Each of their parts gets
  a PathfindingModifier with PassThrough on. Without that, a zombie standing
  in a doorway closes it to the rest, and every one that steps across
  another's route sets it re-routing.
- **A budget.** At most six routes are worked out at once across the server.

### Orders (a game mode's say)

- `Glacier.OrderNPC(model, point, opts)` sends it to `point` (put down on
  the ground below) before anything else, whatever it sees. On the way and
  once there it still swings at anyone in reach. `opts`:
  - `walk`: at a walk, not a run; `sprint`: at a sprint
  - `direct`: straight there, no route
  - `within`: the studs that count as there (1.5)
  - `face`: a point to turn to once there
  - `fight`: one with a gun fires at what it sees on the way, facing it
    (without this it holds its fire until the order is done). Once there,
    it stops: its hands are for what it was sent to do

  `Glacier.OrderNPC(model, nil)` hands it back to its own mind.
  `Glacier.NPCArrived(model)` says whether it got there, and when.
- `Glacier.VaultNPC(model, to, via, seconds)` climbs it over to `to` by way
  of `via` (up onto a sill, then down), whatever is in the way, turning to
  face the way it climbs. It plays
  the kind's `Vault` animation if it has one, and clears any order. Every
  screen also poses the climb itself (Player/BodyPose's `Climb` act): the
  body leans over the sill, hands on it, a knee comes up, the legs go over
  and it drops down the far side -- as big a climb as the sill is high.
  A crawler just slides over.
- `Glacier.StunNPC(model, seconds)` stands it still for `seconds`: no
  moving, turning or attacking (a longer stun wins); `0` lets it go at
  once. The mod menu's Freeze Bots and Zombies' Freeze Zombies stun for
  good and let go with `0`.
- `Glacier.TeleportNPC(model, where)` puts it down at `where` (its feet),
  out of any wall, its route forgotten.
- `Glacier.RiseNPC(model, depth, seconds)` brings it up out of the ground
  where it stands: it starts `depth` studs (5.5) under the floor and is
  lifted to it over `seconds` (1.8), posed clawing its way out (the `Rise`
  act). Effects (dirt, a mound) are the caller's; Zombies' dig spawns use it.

**Acts** (Player/BodyPose): a piece of business posed over whatever a body
is playing, read from its attributes. `PoseAct` names it -- `"Climb"` (the
vault sets it), `"Rise"` (RiseNPC sets it: arms reaching up and hauling)
or `"Tear"` (clawing at boards, arms by turns) -- from
`PoseActStart` (the shared game time, `GameClock.Shared()`). A
`Tear` is given a PULL (both hands in, then yanked back) by setting
`PoseActBeat` to that time, and a SWIPE (one arm up high, then down
and across) by `PoseActSwipe`. A `Climb` or `Rise` runs `PoseActLength`
seconds and is as big as `PoseActHeight` studs. Bodies in an act are not foot-planted.

- `Glacier.SetNPCHome(model, point, roam, keepOff)` moves where it keeps to
  with nothing else to do (its home, the middle of its roam), how far it
  strolls from there, and how near the middle it comes (`keepOff`, none by
  default): with one, it strolls between the two, walks back to its own
  side rather than the middle, and steps out when the middle comes within
  60% of it -- a companion kept on a player stays a few steps off them.
- `Glacier.ArmNPC(model, class)` puts a new gun in its hands, loaded.
  `ArmNPC(model, class, { keep = 1 })` puts the one it had on its body
  (holsters, under Fighting) instead of away, up to that many kept there.
- `Glacier.SwingNPC(model)` plays its `Melee` animation on every client
  and nothing more: the blow is the caller's to deal (Zombies' swipes
  through a window).
- `Glacier.CrawlNPC(model, on, speed, legless)` puts it face down,
  dragging itself along at `speed` (4): drawn with the prone animations
  (`Prone`, `ProneMove`; its kind's own, else the defaults), its root tipped
  so its hit boxes lie down too, never jumping. `legless` (unless false)
  hides its legs, and anything worn on them, and shots stop hitting them;
  blood splashes under its hips. Zombies' crawlers. (A client whose prone
  animation lays the body down itself stands the root back up, so it
  doesn't lie down twice.)
- An air blast (`Specials`) throws an NPC with `Registry.NPC.Push(model,
  velocity, stagger)`: a push with any lift takes it off its feet, and it
  can't steer until it lands, then staggers `stagger` seconds (0.5) before it
  moves again. A body killed mid-throw goes down still flying.
- **Stunned:** `Registry.NPC.Stun(model, seconds)` holds it in place -- no
  moving, turning or attacking -- until then (a shock does this);
  `Registry.NPC.Stunned(model)` says if it is. While thrown or stunned its
  body has a `Stunned` attribute, which a mode reads to hold off its own
  attacks (Zombies: no swipes, no tearing boards).
- `Glacier.SpareNPC(model, target, on)` has it leave `target` (a player or
  an NPC's body) be: never its target, even when hurt by it. Zombies' companion
  spares each round's last zombie this way.
- **Left be for a moment:** a Player's (or an NPC body's) `NPCGraceUntil`
  attribute, a shared game time (`GameClock.Shared()`), makes it
  nobody's target until then -- any NPC chasing it lets it go, and a blow
  already on its way misses. Zombies gives a player two seconds of this
  when they are revived.
- **Watched when you're dead:** the puppet's `Spectatable` attribute true
  puts the NPC among who a dead player spectates (after the players), named
  by its `SpectateName` attribute. Zombies' companion soldiers are. Seen in
  first person with their aim, up and down as well. A number in `SpectateId`
  is for `SpectateOnly` ([MULTIPLAYER.md](https://github.com/HuzzySnuzzy/Glacier-Multiplayer/blob/main/docs/MULTIPLAYER.md#dead)).
- A game mode can also set `reloadScale` and `fireScale` on the NPC's table
  (the second thing `SpawnNPC` returns): 0.5 reloads in half the time, or
  fires twice as often.

Zombies sends each zombie to its window with an order, then vaults it in
once the boards are off. Its companion is moved along with you by
`SetNPCHome`, sent on errands with orders, and armed with `ArmNPC`.

### On a side

Spawned with a team (`SpawnNPC`'s `team`, or the definition's `team`), an
NPC is a friend to that team's players: never their target, nor they its.
Its body carries `NPCTeam`, and unless `mp_friendlyfire` is on, its rounds,
knife and blasts don't hurt those players, nor theirs it.

**`sides = true`** in its definition goes by team alone, for NPCs that play
in a match: its own team's players and NPCs are friends, whatever their
kind, and everyone else is not (on the team `FFA`, everyone). Multiplayer's
bots have it ([MULTIPLAYER.md](https://github.com/HuzzySnuzzy/Glacier-Multiplayer/blob/main/docs/MULTIPLAYER.md#bots)). `Glacier.SideOf(x)` is the side a player or an
NPC's body is on, and `Glacier.SameSide(a, b)` whether two share one.
`Glacier.Friendly(a, b)` is what to ask before picking a target: the same side, two
players in a co-op game, or an NPC that is nobody's enemy.

**One alone.** `SpawnNPC`'s `own` is a table of definition fields for that
one, over its kind's: its look, its aim, its speed. `Glacier.DespawnNPC(model)`
takes one away as if it had never been: no body, no kill.

### A last stand

`Glacier.SetLastStand(x, true)` on a player or an NPC: a lethal hit puts the
body **down** instead (1 health, `Downed` on it, the `WentDown` signal with
the body and the attacker). It takes no more harm while down, and nothing
targets it. A player lies as `SetDowned` has it. An NPC lies on its back
the same way, propped up, and goes nowhere -- but an armed one **keeps
fighting from the floor**: it looks all round itself, turns to what it sees
and shoots, with its usual aim, pace and reloads (`NPCDowned`; no knife, no
grenades). A body model of another shape stays upright.
`Glacier.GetUp(x, health)` stands it up again (half its most by default);
`Glacier.Kill(x)` lets it bleed out (`Kill` takes an NPC's body too).
`Glacier.IsDown(x)` says whether it's down. Zombies uses this for downing
and reviving.

## Behaviours: a kind's own mind

The engine runs every NPC's **body**: senses, routes, walking, climbing,
crowds, swimming, aiming, swings and bites, and what every screen sees. What
a kind **does** with that body can be its pack's own: a ModuleScript in the
pack's `Behaviors` folder. PackServer installs it to
`ServerStorage.NPCBehaviors` (server only).

A kind runs the behaviour its `behavior` names (`DefineNPC("zombie", {
behavior = "Zombie", ... })`, or the **Behaviour** box under Mind in Dev
Tools' NPCs tab). With none named, it runs one named after the kind, if
there is one. Otherwise it uses the engine's own mind, as soldiers and the
engine's zeds do.

```lua
local Behavior = {}

function Behavior.Spawned(ai) end            -- once, as it comes in
function Behavior.Think(ai, now, dt) end     -- every think, about 0.15 s
function Behavior.Hurt(ai, amount, attacker) end
function Behavior.Died(ai, attacker) end

return Behavior
```

**Think runs before the engine's own mind.** Return nothing and the engine
goes on as ever: its order if you gave one, else its own chase, search or
roam. Return `true` and the engine's mind is skipped that time, because you
steered the body yourself. Leave out any hook you don't need. A hook that
errors is warned about once and the engine's mind carries on.

**`ai`**, the NPC as a behaviour sees it:

| | |
|---|---|
| `ai.model`, `ai.kind`, `ai.def` | its body, kind name and definition |
| `ai.data` | what its spawner handed over (`SpawnNPC(kind, where, { brain = t })`) |
| `ai.memory` | a table of your own, per NPC |
| `ai:Position()`, `ai:Target()`, `ai:State()`, `ai:Alive()`, `ai:Now()` | where its feet are, who it is after, the engine's state (chase, attack, order...) |
| `ai:Order(goal, { within, face, walk, sprint, direct })`, `ai:Order(nil)`, `ai:Arrived()` | go there before anything else; back to its own mind; when it got there |
| `ai:Vault(to, via, seconds)`, `ai:Moving()` | over a sill or a gap; true mid-climb |
| `ai:Swing()`, `ai:Stunned()`, `ai:Stranded()`, `ai:Despawn()` | its melee animation; stunned or flung; seconds since it found it can't reach its target; gone |
| `ai:SetAct("Tear")`, `ai:Act()`, `ai:Beat("PoseActBeat")` | a pose act on every screen (Tear, Climb...) and a beat within it |
| `ai:Sees()`, `ai:LastSeen()`, `ai:Forget()` | its target in sight now; where it last saw it, and when; its mind off whoever it lost |
| `ai:Sprint(on)`, `ai:Glance(degrees, seconds)`, `ai:Jump()` | on its way somewhere: at a sprint, with a look to one side (left is more), a hop |
| `ai:Face(point)`, `ai:Stoop(on)`, `ai:SaferSpot()` | where it was sent: turned to a point; down in a crouch; somewhere away from who it is after (or nil) |
| `ai:Pace(scale)`, `ai:Health()` | its walk, run and sprint times `scale` (1: as it spawned); its health and its most (`40, 150`) |
| `ai:Play(name)` | one of its animations, once, on every screen: a body of any shape's (its Animations folder: `"Roar"`, `"Hurt"`), or a person-shaped kind's `animations` |
| `ai:CanWalk(point)` | whether it could walk straight there from where it is: nothing solid between, floor all the way |
| `ai:Stranded()`, `ai:TryAgain()`, `ai:WayLeft()` | seconds since it found it has no way to its target (or false); find out afresh; studs left of the route it is walking |
| `ai:TargetPosition()`, `ai:Sound(key)` | where its target's feet are now (nil: none); a sound key (SoundKeys, or a pack's Sounds) from its head, for everyone in earshot |
| `ai:Tune({ crowd, push, lane, fill, slotRange })`, `ai:Tune(nil)` | how it moves among others: share of `sv_npc_crowd`'s gap, how hard it is shoved apart, share of `sv_npc_flock_spread` (0 = single file), share of the whole width of the way they spread over (`fill`, 0 to 1; none), studs from its target at which it heads for its own spot round them (12); nil = the defaults |

**Dev Tools:** each kind in the NPCs tab has a **Behaviour** button. It
opens the behaviour the kind runs, or (**Add behaviour**) makes one from a
template in the kind's pack and opens it.

**The Zombies pack's zombies** run `Behaviors/Zombie` of [that pack](https://github.com/HuzzySnuzzy/Glacier-Zombies):
walking to their window, tearing the boards, swiping through the gap,
climbing in one at a time, then hunting, climbing back out when there is
nobody to get to, plus growls and being sent back when stuck. The mode hands each one its record and a `world` (the
windows, who can be hit, where everyone is: see the module's header). The
engine's own zeds, and Entropy's, keep the engine's mind.

## Fighting

**Holsters.** An NPC wears guns it isn't holding the way a player does
(README, Gear on the body): a long gun slung on its back, a pistol on its
right thigh, each the weapon's own model at its `holster` spot, swinging a
little as it moves. Which ones: those it had before a new gun was put in its
hands with `ArmNPC(..., { keep = n })` (the Zombies companion keeps its last
gun when it buys a better one off the wall), then its kind's `carry` list
(Dev Tools, NPCs: **Worn on the body**). Left out, an NPC holding a long gun
wears the first pistol in its `weapons` on its hip; `carry = false` (or
"none") wears nothing. It draws one when its magazine runs dry up close
(Its hands, below). A body of any shape has nowhere to put them; a dead one keeps
what it had on. `avi_holsters 0` turns them off with the players'.

**Its hands** (`NPCTactics`), for any armed kind:

- **Swap or reload** (`GunSense`). Its magazine runs dry and it carries
  another gun (its kind's `carry`, a pistol on its hip, or the one it had
  before `ArmNPC(..., { keep })`). It works out how long until the nearest
  thing that fights at arm's length is on it (none at all, with someone
  shooting at it), and:
  - **reloads** if that is time enough, or the reload is as quick as a swap;
  - **draws the other gun** (half a second, the holster draw on every
    screen) if not, and that gun can take at least half the health off the
    nearest one in the time saved;
  - **reloads** all the same if it can't: a starting pistol is no use
    against something with thousands of health.

  Each gun keeps what was in its magazine. It goes back to its own gun as
  soon as there is room to (and to reload it), or once it is quiet.
  `swapGuns = false` never swaps.
- **Topped up.** Quiet for a moment (1.2 s with nothing in sight) with its
  magazine under 70%: it reloads before the next lot come, and after a
  while the gun it carries is topped up too. In a fight, with a quarter of
  a magazine or less and a second to spare, it reloads early.
  `topUp = false` never.
- **Backing off a crowd.** Rushed (`kiteRange`), it backs away from all of
  them, the nearer counting more, not only from the one in front.

And what a kind switches on:

- **`protects = true`**: of what it sees, the one at a friend's back comes
  first -- above all one on a player of its side who is down, then one
  right on a friend, then one on itself -- before the nearest.
- **`knife = { damage = 150, range = 3.4, cooldown = 0.9, time = 0.45,
  push = 14, model = "Knife" }`**: one on top of it gets the knife. The gun
  goes out of sight, a knife is in its hand (`model`, else
  `sv_melee_knife`'s), the arm swings (BodyPose's Swipe), and partway through
  the blow lands and shoves it back. It counts as a melee kill (cause
  `"melee"`).
- **`grenades = { count = 2, item = "dev_nade", crowd = 4, min = 10, max =
  38, cooldown = 9 }`**: a crowd of `crowd` or more within 7 studs of each
  other, `min` to `max` studs off, in sight and with nobody of its side near
  them, gets a grenade thrown into the middle: GrenadeServer's own (the item's
  numbers, or `kind`), thrown overarm (BodyPose's Throw) to land there. Its
  blast never hurts its own side, nor it. `Glacier.SetNPCGrenades(model, n)`
  hands out more (Zombies: two a round).

`Glacier.SetNPCSkill(model, { headshotChance, spread })` sets one NPC's
aim over its kind's (nil: its kind's again). Zombies' soldiers sharpen as the
rounds go up this way.

A **gun** is a real weapon from the registry, with its damage, range, falloff,
armour rules, fire rate, magazine, reload, sound and tracer.
`WeaponServer.ShootFrom` resolves each shot against players' and NPCs' hit boxes. The
NPC supplies the aim. The error cone (`spread`) is wide just after it spots
you and tightens as it settles. **Movement makes you hard to hit by how fast
you cross its view:** its aim trails you by `trackLag` seconds (0.12), so
the error grows with how far you get across in that time, as an angle. A
sprint across its sights close up is hard to hit, the same far off less so,
and running straight at it (a zed's charge) or standing still not at all.
It waits a `reaction` delay before the first shot, fires in bursts
(automatic) or at a pace (semi-automatic), side-steps now and then, and
reloads.

**The spray carries over.** Firing when its target drops, or when it turns
to another, it does not wait a fresh `reaction` or start a new burst. It
swings its aim onto the new target at `swingRate` degrees a second (600),
so a target beside the last is shot almost at once. Its aim is a little
wider for a moment: `switchSpread` (0.5) against a fresh sighting's 1.2,
both settling over a second or so. Against another NPC its gun does `npcDamageScale` of a round's
damage, if the kind sets it, instead of `damageScale`. Entropy's soldiers
do half to you and full damage to a zed.

**A rush.** Armed, with something that fights at arm's length (an NPC with
no gun: a zed) closer than `kiteRange` studs (18), it backs off at a run.
It keeps facing it and firing, holding the trigger rather than bursting.
It goes the way with the most room: straight back if that is open, else
round to either side, never into a wall or a corner. Boxed in, it stands
and fires.

**Calling out.** When one spots someone, or is hurt by someone, it tells its
own side (its kind or faction) within `alertRadius` studs: who, and where.
They turn to it, come at a run to where it was seen, and spot it the moment
it is in view. One already fighting something in front of it carries on. One
that was only told does not pass it on until it sees for itself, so word
spreads as far as eyes do. `sounds.alert` (a SoundKeys key) plays a shout
with it, if the kind has one.

**Too close.** An armed NPC whose target, a gunman (a player, an armed
NPC), gets within `retreatRange` studs breaks off and sprints
(`sprintSpeed`) for somewhere safer. That is ground 16 to 28 studs away
from the threat that it can get to in a straight line, or out of the
threat's line of sight. It does not shoot while running, then turns and
fights from there. It does this every 5 to 8 seconds at most. A rush is
backed off from instead (above).

**Crouching at range.** Settling to shoot at something further than
`crouchRange`, it may crouch (`crouchChance`, decided again every few
seconds). Crouched it holds still, aims tighter (`crouchSpread` times its
spread), and its eyes and hit boxes sink by `crouchDrop`. What you see is
placed as a player's body is: every client puts the feet of the pose
playing on the ground, crouched or not. It stands
again if the target comes inside 70% of that range, and whenever it moves.

**Idle hands.** On its rounds or at its post, an armed NPC now and then looks
its weapon over (`inspectEvery` seconds apart): the weapon's Inspect
animation on its arms and its inspect sound, pausing its stroll for it.

**Water.** NPCs swim (docs/WATER.md):
- **Wading.** Where its feet reach the bottom, it walks.
- **Swimming.** With water up to its chest, it floats with its head and
  shoulders out. There's no gravity on it; it moves at `sv_swimspeed` of its
  pace (0.8) and plays the Swim animation.
- **Getting out.** It climbs out onto a bank up to about 4 studs above its
  feet.
- **Routes.** They prefer land: water costs 20 times as much to cross, so
  it swims when that's much the shorter way.

A kind with `swims = false` keeps out of water instead:
- Its routes refuse water, and it never steps from dry ground into water
  deeper than its knees.
- Anywhere it means to go in the water becomes the nearest dry ground on the
  way: the shore. Someone in the water is chased only that far.
- Armed, it shoots them from the shore, at any distance within its gun's
  range. Unarmed, it waits at the edge.
- Someone with their head under water can't be seen or heard from dry land,
  so a dive loses it, and after its `memory` it gives up.
- One spawned in water swims all the same.

**Melee** (`melee`, used when it has no gun) is a blow at `range` studs. It
lands if you are still in reach after `windup` seconds, measured from where
players see the NPC (a beat behind the server), not from a step ahead.

**Reacting.** A shot NPC knows who shot it and turns to them. It only fires
once it has them in view and its `reaction` time has passed. Reaction is to
*seeing* someone, not to knowing of them. Its look is
`animations.Melee`, if the kind has one.

### NPC against NPC

A kind names its **faction** (`faction = "human"`, `"zombie"`, any word),
and the factions it **hunts**. It fights an NPC of a hunted faction exactly as
it fights a player: spots it (or, omniscient, always knows), chases it, shoots
or claws it. Left out, `hunts` comes from its faction:

| Faction | Hunts |
| --- | --- |
| `human` | `zombie` |
| `zombie` | `human` |

`hunts = { "all" }` fights every NPC that is not of its own kind or faction.

So every human NPC goes for every zombie of whatever kind, and every zombie
goes for humans as well as players: a new kind only has to say which it is.
NPCs of one kind, or of one faction, are on the same side. They never target
each other, a stray hit does not start a fight between them, and a gun's
rounds pass straight through its own side. Any other NPC that hurts one
becomes its target, as a player who shot it would. Players are fought as
before (`hostile`, `team`); `hostile = false` stops it going after players,
not the factions it hunts.

NPCs are tagged `AimAssistTarget` (controller aim assist helps onto them),
keep their own collision group, and stay dead under `mp_respawn`.

## Definition fields

All optional.

| Field | Default | |
| --- | --- | --- |
| `displayName` | the kind's name | |
| `health`, `armor`, `helmet` | 100, 0, false | |
| `weapons` | none | item classes; one at random per spawn |
| `protects` | off | `true`: of what it sees, the one at a friend's back first (Fighting, below) |
| `knife` | none | `{ damage, range, cooldown, time, push, model }`: one on top of it gets the knife |
| `grenades` | none | `{ count, item or kind, crowd, min, max, cooldown, first }`: one into a crowd (`crowd = 1`: at anyone); `first = { 5, 30 }`: none before that many seconds |
| `strafe` | `{ every = { 1.5, 3.5 }, far = { 3, 7 } }` | its side-steps as it shoots: seconds between them, and studs |
| `swapGuns`, `topUp` | on | `false`: never draws the gun it carries when dry up close; never reloads early when quiet |
| `carry` | a pistol from `weapons` while it holds a long gun | guns worn on its body, not held (holsters, below); `false` none |
| `melee` | none | `{ damage, range, cooldown, windup }` |
| `animations` | the players' | `{ Idle, Walk, Sprint, Jump, Fall, Melee, Death = asset id }` swaps |
| `walkSpeed`, `runSpeed`, `sprintSpeed` | 10, 16, 26 | a number, or `{ min, max }` rolled per spawn; sprint is for running to cover |
| `senses` | `"sight"` | or `"omniscient"` |
| `sight`, `fov`, `noticeTime` | 160, 120, 0.8 | studs, degrees, seconds to spot someone close and dead ahead |
| `hearing`, `gunHearing` | 14, 110 | studs: a running player's steps; a gunshot |
| `memory` | 10 | seconds a lost target is searched for |
| `roam`, `leash` | 30, none | studs from where it spawned; the leash holds only out of a fight |
| `engageRange` | 140 automatic, 70 otherwise, melee range unarmed | |
| `reaction`, `spread`, `headshotChance`, `damageScale` | 0.45, 2.5, 0.1, 0.6 | |
| `trackLag` | 0.12 | seconds its aim trails a moving target (above) |
| `switchSpread`, `swingRate` | 0.5, 600 | a spray carried onto a new target: extra aim error for a moment; degrees a second it swings |
| `npcDamageScale` | `damageScale` | of a round's damage against another NPC |
| `kiteRange` | 18 | studs: backs off a rush, firing; 0 never |
| `burst`, `burstPause`, `pistolPace` | {3, 6}, {0.35, 0.8}, {0.28, 0.55} | |
| `alertRadius` | 60 | studs its call reaches; 0 keeps quiet |
| `retreatRange` | 8 | studs: armed, with a gunman this close, it sprints for cover; 0 never |
| `crouchRange`, `crouchChance`, `crouchSpread`, `crouchDrop` | 60, 0.6, 0.6, 1.3 | crouching to shoot at range; 0 range never |
| `inspectEvery` | {20, 45} | seconds between weapon inspects on its rounds; false never |
| `team` | none | a Team name whose players it ignores |
| `sides` | false | true: friend or foe by team alone, NPCs too (On a side, above) |
| `hostile` | true | false: only fights players who hurt it (it still hunts its `hunts`) |
| `faction` | none | what it is to other NPCs: `"human"`, `"zombie"`, ... |
| `hunts` | its faction's | NPC factions it fights on sight: `{ "zombie" }`; `"all"`: every NPC not of its side |
| `look` | none | `{ shirt, pants, tshirt, face, hair = { asset ids }, accessories = { ids }, skin = { Color3 }, avatar = { user ids }, otherwise = another look, if the avatar cannot be had }`: one of each list at random (accessories all worn). A kind's settings (NPCs tab) go over it |
| `agentRadius` | 1.8 | the width routes are planned for (at least half its hull's width) |
| `rig` | the players' body | a body model of its own: a name in `ServerStorage.NPCRigs` (a pack's `NPCs/Rigs`), or a Model. R6-shaped, or any shape with `BodyShape = "Free"` on it (A body of its own, above); `look` is not put on it |
| `swims` | true | swims in deep water (afloat, head out, `sv_swimspeed` of its pace; climbs out at banks); false: keeps out of water |
| `jumps` | true | false: never jumps; walks up steps (2.2 studs) and no higher, and its routes leave out jumps and jump links |
| `drops` | 0 | studs it will drop off a ledge, over a rail if there is one, after somebody below it; 0: never (zombies: 30) |
| `runAnimAt` | past `sv_maxspeed` | studs a second at which it plays its run (`Sprint`) instead of `Walk` (a zombie runner: 11) |
| `walkPace`, `runPace` | `sv_maxspeed`, `sv_sprintspeed` | studs a second its `Walk` and run are made for: each plays at 1 there |
| `animations.IdleConfused` | Idle | looped: standing lost (below) |
| `corpseTime` | `sv_npc_corpsetime` | |
| `wardrobe` | none | a table you keep for one that comes back again and again (a multiplayer bot): its body, dressed, is kept there after its first life and copied for the next ones, so the look is not put on all over again |
| `deathEffect` | none | `"shatter"`: it breaks like glass on every screen when it dies -- shards of every part, thrown the way the blow went, glass breaking -- with no ragdoll, gore or pool (give it a short `corpseTime`) |
| `bloodColor` | blood | a Color3: what its hits throw (ice, oil) |
| `breath` | unless its faction is `"zombie"` | whether its breath shows in the cold ([REGIONS.md](REGIONS.md)): the dead have none |
| `dropWeapon` | true | its gun falls where it dies, with what was in it (`sv_dropOnDeath`); false keeps it, for a kind whose `onDeath` drops its own |
| `sounds` | none | `{ melee = key, alert = key, death = key }` (SoundKeys); a gun brings its own. `death` left out plays the shared `death` key (anyone's death); `false` is silent |
| `build(puppet, npc)`, `onSpawn(npc)`, `onDeath(npc, killer)` | | |

Spawn options: `weapon`, `team`, `roam`, `leash`, `own`. `npc` tables carry `id`,
`name`, `body` (the hull), `model` (the puppet), `root`, `pos` (feet),
`weapon`, `stats`, `state`, `target`, `home`, `roam` and `leash`.

## Can't get to them

A melee NPC whose target is somewhere its routes don't reach (up on
something it can't climb, across a gap) stops running at the wall. It
goes to a spot it can see them from, the closest its route got or a point
on a ring round them on the ground near its level, and waits there facing
them. With nowhere like that it stands lost and plays `IdleConfused`.
Every three seconds it checks again whether they can be reached (they came
down, a door opened) and goes back to the chase if so. A game mode can ask
how long it has been since one found it can't reach them with
`G.NPCStranded(model)` (seconds, or false) -- counted from then, whether it
stands lost or walks between lookouts; Zombies has such a zombie climb back
out of its window and go home after `sv_zombies_stranded` seconds (12).

"Can't reach" is judged by where the route ends: within about 3.5 studs of
them (and 4 up or down) is reaching them, whatever the pathfinder calls it.
Someone backed against a wall, into a corner or up to a window stands where
routes keep a body's width off, so the best route ends a stud or two short
of their feet, and that still counts. A route that can't even start (the
NPC wedged against a wall or a crowd, or up on a sill) doesn't count either
way: it tries again a moment later -- unless that keeps happening (four
times running, over three seconds, without it moving four studs): then it
is stuck somewhere with no way out, a pit or a corner, and counts as not
reaching them, so it stands lost and a game mode can bring it back. Other
NPCs' bodies are never in a route's way.

Someone in the air (a jump, a fall) is chased to the floor under them,
where they will land: chasing the point in the air made a chaser switch
between walking straight at them and asking for a route every time they
hopped.

## In a player's way

Players never meet a body as geometry: not its arms, its head or what it
wears. What is in your way is the **collision box** it moves as, an NPC's
hull or another player's `RawBody`, standing where the body is drawn and
square to the world like your own (`Player/BodyBoxes`). You can't walk into
one, and you're slid off it rather than standing on its head. One walking
into you pushes you sideways, swept against the world, so it never puts
you through a wall; pinned against one, you stay put. Which side of one
you're on is remembered while you overlap it, so being pressed past its
middle never lets you out the far side, and nothing of your own movement
goes into one you touch. A corner that catches you by less than
`mv_cornerSlide` is slipped round.

An NPC's box counts `mv_npcBlockAbove` (3) studs higher, so a horde can't
be hopped over: cornered, the way out is through them dead. Another
player's is just the box, crouched and prone included, and so is a bot's
playing as one. Dead or downed, nobody is in the way.

| | |
|---|---|
| `mv_npcBlock 0` | players walk through NPCs |
| `mv_playerBlock 0` | players walk through each other |
| `cl_showbody 1` | draws the boxes: yours solid, the others' in green |

The server keeps its side of it too: an NPC never steps into a player's
box. It stops at the side of it, and one already in it backs off.

Shots have nothing to do with this: they hit the body you see.

## A horde, not a heap

NPCs keep `sv_npc_crowd` studs (1.2) of room between their bodies: each
is steered off the others near it, harder the closer they are, whether
standing or walking. `0` lets them bunch up.

**They move as a crowd** (`sv_npc_flock`, on). An NPC that needs a route
takes a fresh one from another within 14 studs on the same floor that is
after the same thing (the same target, or a goal a few studs from its own),
and gets on it at the nearest of its points it can walk straight to. So a
group heads the same way as one body, and the route is worked out once for
all of them, not once each (routes are worked out at most six at a time
across the server, so a horde no longer waits its turn). A shared route
goes stale with the one it came from and is worked out again by whichever
asks first. Each keeps to its own side of a route by up to
`sv_npc_flock_spread` studs (1; `0`: none), the same side every time, so a
crowd spreads across a corridor instead of queueing down its middle. Never
at a jump or the route's end, and only where it can walk to.

**Wall to wall** (`ai:Tune`'s `fill`, 0 to 1; the Zombies pack's horde has
1; `CrowdLanes`). At each point of the shared route the floor there is to
either side is measured, to the wall or the edge, once for all who walk it,
up to 14 studs across. Each heads for its own place across that, which
wanders a little as it goes: one takes a corner tight, another wide, and
nobody has to go through the same spot. With a line of its own a faster one
comes past the slower ones. It goes on to the next point once it is level
with this one and can walk on from there. Straight at you from far off they
stay abreast, and close in over the last of it. `sv_npc_flock_spread 0`
turns this off too.

**As near as it gets.** Where the way there falls short (a wall or a shut
door between), it stands at the end of it and looks for another way every
second and a half. It does not walk at the wall and back.

## Seeing their routes

`ai_showpaths 1` (or the mod menu's **All Players > Show AI Routes**)
draws every NPC's route in the world, live, a few times a second. It's
drawn on the server, so Studio's Server view shows it as well as every
screen in play:

- **The line**, from its feet through every point it still has to go. Each
  route has its own colour, and NPCs sharing one (a crowd) share its colour
  and a thicker line. White is "straight there", no route needed.
- **Its end:** a green ball where the route gets there, a **red** one where
  it falls short, with a red line across the gap to where it wanted to be.
  The small yellow ball is that goal.
- **Over its head:** what it's doing (`chase`, `order`, `search`,
  `STRANDED`, `(lost)`) and how it is getting there (`crowd of N, one
  route`, `own route`, `straight there`, `working out a route`, `no route`),
  then `reaches` or `FALLS SHORT`. NPCs standing together share one label,
  `-- N here --` and each different line once with how many (`6x chase:
  straight there, reaches`).

"Straight there" means its straight-line test (open ground, nothing at knee
or chest height, floor all the way) said it could just walk. When a straight
walk stalls anyway (a shape the test doesn't see, a lip), the NPC stops
trusting the test toward that spot for five seconds and asks the pathfinder,
which knows the real shapes.

A pile of them in one spot with red gaps running off toward you means the
pathfinder finds no way from there to where you are. Either you're
somewhere nothing can walk to (the top of a wall, a ledge, a box), or the
way is shut to their route: routes keep a body's width (`agentRadius`,
1.8) off walls, so a doorway or gap much under 4 studs wide, a step over
about 2, or a missing bit of floor stops them though a player gets
through. The red line ends where they gave up.

## Not here yet

No cover-seeking and no grenades. NPCs do not hear each other's gunfire
(players' shots only), and NPC teams follow factions, not Teams.
