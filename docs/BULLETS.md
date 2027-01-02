# Bullets through and off things

A bullet does not stop at the first thing it hits. At every surface it
can **glance off** or **go through**. If it does neither, it stops there.
Players' and NPCs' shots work the same way.

The path is worked out in `ReplicatedStorage.GlacierModules.BulletPath`. The server runs it
to decide the shot (`WeaponServer`), and the shooter's client runs the same
function to draw the shot at once (`Player/Bullets`). The only chance in it
is the ricochet, rolled from the shot's own seed (the one the spread already
uses), so the shooter sees the path the server settles on. They differ only
where the two see a different world.

## At each surface

1. **Ricochet.** The flatter the bullet meets a surface, the likelier it
   glances off. The chance is highest at a grazing hit and falls to none at
   `maxAngle` degrees off the surface. It is the weapon's `chance` times the
   material's bounce (below). Off it goes, mirrored, with `spread` degrees of
   scatter, carrying `damage` of what it had. A shot glances `bounces` times
   at most.
2. **Penetration.** Otherwise it goes through if the surface is thin enough.
   Its thickness along the bullet's line, times its material's density, is
   what that costs. The cost comes out of the weapon's penetration power, and
   what is left carries on to the next wall. Each wall passed takes at least
   a tenth of the damage, and more the more of the power it ate:

   `damage x= clamp(0.9 - 0.6 x cost / power, 0.1, 1)`

3. **Stop.** Otherwise the bullet stops here.

**A body** (anything with a Humanoid: a player, an NPC, a dummy) is hit,
then gone through if the round has the power for it -- a **collateral**.
Each body costs `sv_penetration_body` (2.5) of the power, whatever its
size, and takes damage off as a wall of that cost would. A round goes
through `sv_collateral_max` (5) bodies at most, or the weapon's own
`collateral`. So an AK (power 3) goes through one body, with 40% of its
damage left for the next; a pistol or an M4 stops in the first; a weapon
with `penetration = 100` goes through every body in a row, each taking
about 12% less than the one before. Dead bodies are never in the way.

These always stop a bullet:

- **Terrain and water.** Never pierced. At a shallow angle a bullet can
  skip off them.

## What it hits

- **Every body** along the path takes the shot, nearest first, at the
  damage the round still has when it gets there (one hitmarker for the
  shot). Falloff counts the whole distance flown, through walls too, and
  armour and headshots work as usual. A hit through a wall gives a
  hitmarker like any other.
- **A Destructible** (docs/PROPS.md) takes the bullet's damage at every
  surface on its path. It does not matter whether the bullet went through,
  glanced off or stopped. A pane of glass breaks and the bullet carries on.
- **The dead** (ragdolls) are pushed where the round meets them; it goes
  on through.
- **Loose things** -- a gun on the floor, an item, a dropped bag: any model
  with the attribute `GlacierLoose`, or anything in a folder with it
  (`workspace.WeaponDrops`; a pack's drops folder, as Entropy Station's) --
  are gone through the same way and pushed by the server where the round
  met them: knocked along the shot and a little up, spun by where it
  struck, harder for a heavier round (damage x 0.2 studs/s, 3 to 18, times
  `sv_loose_push`). One lying anchored, set down as a prop, becomes a thing
  that falls the first time it's shot: an invisible box of its outline does
  its physics, colliding with the world but not with bodies or other drops.
  Everyone sees the same fall (the server owns them). Movement never treats
  them as ground.
- **Player clips** -- parts with the attribute `PlayerClip`, the invisible
  boxes mesh props are walked on (Dev Tools' Props tab) -- are not there to
  a round at all: it goes straight through to the mesh itself.
- **Spent shells and dropped mags** are each screen's own: a round passing
  close knocks them along, and one striking the floor or a wall near them
  throws them off it, the nearer the harder; a settled one wakes for it
  (`cl_shells_shootable`).

Everyone sees a tracer down each stretch of the path. There is a hole where
the bullet went in, another where it came out, and a mark where it glanced.

## Weapon stats

Both are optional, in the weapon's module.

```lua
penetration = 3,     -- power: studs of wood (density 1) it can go through; a body costs 2.5
collateral = 3,      -- bodies one round goes through at most (instead of sv_collateral_max); 0: none
ricochet = {         -- or false: never
	chance = 0.25,   -- at a grazing hit, before the material's bounce
	maxAngle = 20,   -- degrees off the surface where the chance reaches 0
	damage = 0.6,    -- of what it carried, after a glance
	bounces = 1,     -- most glances per shot
	spread = 3,      -- degrees of scatter off the mirror direction
},
```

**Defaults.** Without `penetration`, a weapon's power comes from its slot
and damage: 2.5 for a primary or 1.4 for anything else, times
`damage / 30` (held between 0.75 and 1.6). A weapon with a `range` under 20
(a blade) gets none. Without `ricochet`, every gun gets the values above.

| Weapon (examples) | Damage | Power |
|---|---|---|
| AK-47 | 36 | 3.0 |
| Negev | 35 | 2.9 |
| M4A1 | 22 | 1.9 |
| Glock | 30 | 1.4 |
| USP | 25 | 1.2 |

**Water:** a round meeting water splashes in and goes on under the surface
at half its damage, hitting what is below, for `sv_water_bullet_reach`
studs (6) before it stops. 0: water stops it at the surface.

**Shotgun pellets** (`pellets`, `pelletSpread`): see docs/PACKS.md. Each
pellet is a round of its own here: through, off and into things as any.

## Being shot, and shooting

- **Flinch:** a weapon's hit knocks your view (by the damage, harder to the
  head, partly away from where it came from), then it eases back. The
  camera's only: where your shots go does not change, so they stay where
  the server traces them. `sv_flinch` (1; 0 off).
- **Tagging:** just after a hit you are slowed (`sv_tagging`, 0.55 of your
  speed) and get it back over `sv_tagging_time` (0.4 s). Falls, hunger and
  the like do neither.
- **Under fire:** rounds passing within 8 studs of your head -- whizzed or
  not, players' and NPCs' -- build up suppression, more the closer they
  came: the view shakes a little and the picture drains, darkens and
  softens, fading a moment after the last. `cl_suppression` (0..2, 1;
  Settings: "Under fire"). It never changes where your shots go.
- **Against a wall:** the gun slides back from a wall in front of its
  muzzle; past a third of the way it is lowered (tipped down by
  `vm_pushbackRotate`, 28 degrees at full), and pushed `wp_wallBlock` of the
  way back (0.6; 1 never) it will not fire until you step back. Only what
  you can see counts as a wall: bodies (living or dead), dropped guns and
  shells don't, and nor does anything invisible -- a clip brush, a trigger,
  a barricade's window, an invisible wall (a part at 0.95 transparency or
  more, with no decal or surface GUI showing on it). A blade (`slot =
  "melee"`, or a reach under 20 studs) goes back a third of a stud at most,
  is never lowered and always swings (`GlacierModules/WallPush`).
- **An arm right at your eyes** (a swing, a run of your avatar's own): in
  first person, something swung is moved off from your eyes for as long as
  an arm would fill the view (`vm_armclear`, 0.8 studs at most). A gun is
  never moved, and nothing is done down the sights. With empty hands the
  arms you see are your body's own: nearer than `avi_fadeoutdist` studs (1)
  they start to fade, and at two fifths of that they are not drawn. What is worn
  on them or held in the hand goes with them, or by itself when only it is in
  the way. `avi_nearview 1` (Settings: "See through what is too close"; off unless a
  player turns it on): what is in the way even so goes see-through as well,
  the arms on a gun too, and in third person whatever of you comes within
  `avi_fadeoutdist_third` studs (4) of the camera (`GlacierModules/NearView`).

## Materials

**Density** is the cost per stud of thickness. Anything not listed here
costs 2.5.

| Material | Density |
|---|---|
| ForceField | 0.1 |
| Glass | 0.25 |
| Fabric | 0.5 |
| Foil | 0.8 |
| Wood, WoodPlanks | 1 |
| Plastic, SmoothPlastic, Neon | 1.2 |
| Ice | 2 |
| Concrete, Brick | 4 |
| Cobblestone, Pebble, Marble, Granite, Slate | 5 |
| Metal, DiamondPlate, CorrodedMetal | 6 |

Some examples with a rifle (power 3):

- A 1-stud plastic wall: through, with about 2/3 of the damage left.
- 1 stud of wood planks: through, with about 70% left.
- 1 stud of concrete: stops it.
- Half a stud of concrete: through, at half damage.

A pistol (power 1.4) gets through a 1-stud plastic wall with about 40% left.

**Bounce** multiplies the ricochet chance. Anything not listed here is 1.

| Material | Bounce |
|---|---|
| Metal, DiamondPlate | 1.5 |
| CorrodedMetal | 1.3 |
| Ice | 1.2 |
| Water, Plastic, SmoothPlastic | 0.8 |
| Wood, WoodPlanks | 0.4 |
| Glass | 0.2 |
| Fabric, Grass, LeafyGrass, Sand, Ground, Mud, Snow | 0 |

Both tables are `BulletPath.DENSITY` and `BulletPath.BOUNCE`. A pack can
change entries in them at load.

## Flying rounds

With `sv_ballistics` on (the default), a gun's bullet **travels**. It
leaves the muzzle at its speed, drops under gravity, slows in the air, and
takes time to get there. It still goes through and off things by every rule
above.

**Air drag:** `bullet.drag` is the share of its speed a round loses a second
(`sv_bullet_drag`, 0.2). Slowing as it goes, it hangs in the air longer and
its path bends down more and more steeply with range -- the real arc, not
the same parabola at every distance. Guides: a pistol round ~0.45, an SMG's
0.4, a rifle's 0.2, a sniper's 0.1, a shotgun pellet 0.6. With
`bullet.dragDamage = true` its damage falls with the speed it has lost too
(falloff does that job already, so use one or the other). Dev Tools'
bullet rows show, for 100, 300 and 600 studs, how long it takes, how far it
has dropped and how much speed it has left.

**How it's flown:**
- **In steps:** `BulletPath.NewFlight` / `StepFlight` fly it in steps. Every
  step ends exactly on the round's true curve: gravity is constant, and the
  drag (a pull back in step with its speed) has an exact answer too.
- **Screens and server:** screens take short steps (1/120 s) for a smooth
  trail. The server takes longer ones, a frame's worth and at most 1/20 s,
  for less work; a longer step only cuts the corner between two points of
  the curve, by about 2 hundredths of a stud.
- **Everyone agrees:** the server, the shooter and everyone watching put the
  same round in the same place at the same moment, with the same seeded
  ricochet rolls.
- **Only nearby bodies:** at each step the server rewinds and tests only the
  players and NPCs near the round's stretch. A round in empty air costs one
  world raycast a step.

**Hitting what you saw:**
- **Players:** the server tests each step's stretch against players where
  the shooter saw them at that moment of the flight: the shot's time plus how
  long it has flown. That's the same lag compensation a hitscan shot gets.
- **NPCs, dummies, the world:** NPCs are tested the same way; dummies and the
  world as they are.
- **The same spread on both sides:** your screen rolls each shot's spread
  from a seed the server shares, and the server rolls it from your
  screen's own numbers: the time between your shots as you fired them (no
  longer than they arrived plus 0.15 s) and how fast you were moving (no
  slower than friction could have stopped you since your last position
  sample). So a shot you saw land on a head lands there on the server too.
- **Checking it:** `sv_showimpacts 1` (with `sv_cheats 1`) puts a red box
  where your screen drew each of your shots land and a blue one where the
  server's did. Where they part is a shot that didn't count.
- **Travel time on the way:** the part of the flight that happened while the
  shot was travelling to the server is flown at once.
- **Collateral:** what a round has spent on bodies carries from one step to
  the next.

**What you see:**
- **Your own round** leaves your muzzle the moment you fire.
- **Everyone else's** comes from one launch message; a stop message says
  where it ended on a body.
- **The look:** a small glowing sphere, or the weapon's `bullet.model`.
- **Trails:** a faint trail on every round, and a bright streak on **tracer
  rounds** (`tracer.chance` of them).
- **Hitscan shots** (`ballistic = false`, or `sv_ballistics 0`) are drawn
  down their whole path at once: a faint trail that fades over a quarter
  second (`bullet.trail`, `cl_bullet_trails`), and the tracer streak. Give
  the weapon a `beam` for a railgun's beam instead -- in Dev Tools, Weapons
  > Bullet > HITSCAN BEAM:

  ```lua
  beam = {
  	color = Color3.fromRGB(120, 200, 255),
  	width = 0.25,        -- studs
  	life = 0.8,          -- seconds it takes to fade
  	transparency = 0.1,  -- how see-through it starts
  	glow = true,         -- neon
  	shrink = true,       -- it thins as it fades
  },
  ```

  `beam = false`: no trail at all, only the tracer.

**NPC soldiers** lead a moving target and aim above it by the drop.

**Weapon stats:**
```lua
ballistic = false,      -- this one stays hitscan
bullet = {
	speed = 2400,       -- studs/s (sv_bullet_speed)
	drop = 1,           -- of sv_gravity; 0 flies straight (sv_bullet_drop)
	drag = 0.2,         -- share of its speed lost a second (sv_bullet_drag); 0: none
	dragDamage = false, -- its damage falls with the lost speed too
	life = 3,           -- seconds before it is gone
	model = "RifleRound",  -- a Model at the ReplicatedStorage root (a pack's Assets); false: a sphere
	size = 0.12, color = Color3.fromRGB(255, 225, 170), trail = true,
},
tracer = { chance = 0.3, color = ..., width = 0.05 },  -- which rounds glow
```

Blades and thrown `projectile` weapons never fly this way: thrown things
have their own flight (docs/CLASSES.md).

**The game's own round and case.** A weapon that names no `bullet.model`
flies `sv_bullet_model` (`BulletProjectile`), and one that names no
`shells.model` throws `sv_shell_model` (`Case`): Models or parts at the
ReplicatedStorage root, which is where a pack's `Assets` go, so the Base
pack's `Assets/BulletProjectile` and `Assets/Case` are every gun's unless it
says otherwise. Neither there: the sphere and the brass cylinder.
`bullet.model = false` / `shells.model = false` on a weapon keeps the
sphere / cylinder.

**Which way round** (`ModelAxis`): a round flies nose first along its
longest side, and a case lies the way the brass cylinder does, whichever
way the model was built. When the longest side isn't the right one, or the
round flies backwards, set the attribute `ForwardAxis` on the model to the
side that is its nose, in its own space: `X`, `-X`, `Y`, `-Y`, `Z` or `-Z`.

**In Dev Tools, the Bullets tab** does this by eye. It lists every model
the game flies or throws out (`BulletProjectile`, `Case`, and any a weapon's
`bullet.model`, `shells.model` or `projectile.model` names, found in packs'
Assets), or the selected one. The preview places it exactly as the game
does, going right, with a green arrow the way it goes: as a round, a case
or a thrown thing, from the side or from above. **Nose** picks the side
that should point along the arrow (`X` ... `-Z`), **Flip** turns it end for
end, and **Auto** goes back to its longest side. It's written on the model
in the pack's Assets as `ForwardAxis`, which Play installs.

**Shot test** (same tab): pick a weapon and it plays one shot out in
Studio, without Play. A small range is built high above the map with the
gun on it, and the round and case that one shot makes fly, using the
weapon's own speed, drop, models and nose. Eight passes: full speed, slow
motion (`Slow motion` sets how slow, 0.05 by default), then both following
the round, both following the case, and both **from the side**; or any one
pair. From the side, the camera stands off the gun's right, close enough
to see the round, and pans along with it down the range; the flight is
drawn as a bright line as it goes, against a black backdrop, with a faint
straight line at the muzzle's height to read the drop against and the
distance every 50 studs. A pass ends once there's nothing left to
watch: the fixed view near the gun stops when the round has left it, a
reload's case comes after its delay in real time even in slow motion, and a
case that falls off the range or won't settle is let go after 6 seconds.
The whole range sits in a black room (no shadows cast, so it's still lit),
so every pass is seen against black, and every part of the test is locked,
so a stray click in the 3D view doesn't pick one up. The camera goes back
afterwards and the range is removed (it's never saved with the place). The
weapon tab's muzzle placing and the Props tab's collision editing put their
copy in a black room too.
The round flies exactly as in the game. The case is a stand-in for Roblox's
physics, which Studio doesn't run outside Play: close, not the same.

**Textures** (same tab): every surface's impact images, tinted as they're
drawn, with its bullet hole, and the muzzle flash's default images.

**In the Weapons tab**, settings another setting makes pointless are greyed
out under a red line saying which one: a flying round's speed and look on a
hitscan gun, everything on a blade, shells with "Throws shells" at never,
the sphere's size and colour once `bullet.model` is set, the flash's look
when the gun's MuzzleAttachment carries emitters of its own, and the
scope's picture rows with the overlay off. Clicking one says why. Image
settings (the flash's images, the scope's picture) show a thumbnail, and
**Show on the screen** puts the scope's overlay over Studio's view as the
game draws it, at its `scale`.

At the default speed, 2200 studs/s, a round drops under 1 stud by 300 studs
and about 7.5 by 1000. A sniper at 3200 drops about 3.5 by 1000. Dev Tools'
Weapons tab shows a weapon's drop at 100, 300 and 600 studs.

## Effects colour

`fxColor = { r, g, b }` on a weapon draws its muzzle flash and its tracers
(and a hitscan trail or beam) in that colour, over their own. It is plain
data, so a derived gun can carry it: a camo's `fxColor` puts it on any gun
wearing that camo (docs/ATTACHMENTS.md), and Zombies' upgraded guns fire
deep purple this way.

## Scopes

Give a weapon a `scope` and alt fire (`+attack2`) zooms in while it's held
(`cl_scope_hold`, on by default). With it off, each press goes one zoom level
further, then out (Settings, Gameplay: **Scope** Hold / Toggle).

```lua
scope = {
	zoom = { 40, 15 },        -- field of view at each press (or one number)
	overlay = true,           -- a picture over the screen; false: an iron sight or red dot (the gun stays in view)
	image = "rbxassetid://",  -- the picture (square, its middle clear); a plain black lens when left out
	sideBars = true,          -- black past the picture's square, either side; false: the world shows there
	scale = 1,                -- the picture's size: 1 is the screen's height, 1.2 bigger, 0.8 smaller
	sensitivity = 0.45,       -- look speed while in, times this
	spread = 0.25,            -- inaccuracy while in, times this
	hipSpread = 4,            -- inaccuracy out of it, times this
	time = 0.15,              -- seconds to zoom in
	unscopeOnFire = true,     -- a bolt action: out after each shot, back in when it is ready again
	hideViewmodel = true,     -- the gun out of sight while in (an overlay's default)
},
```

**While in:**
- The crosshair fades out as you go in (and back as you come out); a
  charge weapon's charge bar (and the rogue's stealth bar) stays, over the
  picture.
- The overlay grows from a little smaller to its full size and fades in
  over the last part of the zoom, and shrinks and fades the same way out:
  quick and slight.
- The view narrows smoothly and the mouse slows.
- The view holds steady: the camera bob and strafe roll shrink by as much
  as the zoom magnifies them, and the eye stops following the body's
  animated head.
- With an overlay, the gun is hidden behind the picture.
- In third person it goes to first person while you're in, and back once
  you're fully out: a zoom from behind your own head showed your head.
- **Checking it:** `scope_debug [seconds]` watches the scope and the
  camera for a few seconds (3 by default) and reports: how often the FOV
  changed; at which point in the frame it was off the zoom, and what it was
  (render start, after the game's frame, last before drawing, before and
  after physics); how much the view turned on its own, not from the mouse;
  whether the scope was blocked (sprinting, reloading); and every client
  script running that isn't Glacier's, since a leftover zoom or camera
  script writes the FOV too.
- **The zoom wins:** while scoped, the zoom is written again last thing
  before each frame is drawn, so a script that sets the FOV earlier in the
  render step can't undo it.

**Animations and sounds**, each only if the weapon has it:
- **Animations:** `ScopeIn`, then `ScopeIdle` (looped) for as long as
  you're in, `ScopeFire` for each shot, and `ScopeOut` on the way out.
- **Sounds:** `ScopeIn` and `ScopeOut`.

**Coming out:** a reload, a weapon change, a sprint, a vehicle or death
takes you out of the scope.

**Accuracy:**
- **The server's call:** the server rolls the tighter `spread` only once it
  has seen you in, on that weapon, for most of the zoom time. A shot the
  instant the button goes down is a hip shot, at `hipSpread`.
- **Your crosshair** shows the same.

## Aiming down the sights

Every gun with no scope of its own aims down its sights with alt fire, in
every mode. `ads` in its module says how; `ads = false` keeps a gun from it.
With `sv_ads 0` only the guns that have `ads` aim. Blades, fists, shields and
grenades never do. It works like a scope with no picture: held
while alt fire is (`cl_ads_hold`; Settings > Controls has *Aim down
sights: Hold / Toggle*), the view narrows a little, the mouse slows, the
crosshair gives way to a small dot of its own (`cl_ads_crosshair`: `dot`,
with tiny ticks that open as moving spreads your shots; `cross`, the ticks
always; `off`), hit markers still show, and the bob and sway mostly stop. Out on a reload, a weapon
change or a sprint.

**Where it lands:** aimed (and settled in), a shot goes **on the sights**:
where the view points as you fire it (its recoil as shown, the first-shot
kick, a flinch), with none of the gun's standing spread or the bloom of
firing. Moving and jumping still throw it, by `weapon_spread_ads_scale`
of what they do from the hip (0.5; 0, as in Multiplayer: not at all). The
recoil still climbs the view between shots, so a spray walks up the sights.
The server rolls the same spread from the same numbers.

```lua
ads = {
	zoom = 56,              -- field of view aimed (default: 0.85 of the player's)
	sensitivity = 0.8,      -- look speed aimed, times this
	spread = 0,             -- the gun's standing spread and bloom aimed, times this (0: on the sights)
	moveSpread = 1,         -- the spread moving and jumping add aimed, times this
	hipSpread = 1,          -- inaccuracy from the hip, times this
	time = 0.2,             -- seconds to aim in (coming out is a third quicker)
	moveSpeed = 0.5,        -- your speed aimed, times this (default: sv_ads_movespeed, 1)
	offset = Vector3.new(-0.6, 0.35, 0.3), -- the viewmodel's place aimed, by hand
	sight = "AimAttachment", -- what on the gun to put on the line of fire
	distance = 1.1,         -- studs from the eye the sight comes to (left out: as far off as at the hip)
},
```

**The gun, aimed:**
- **With an `Aim` animation** in `viewmodelAnims` (Dev Tools offers it):
  it plays once going in and holds on its last frame, then plays backwards
  coming out, stretched to last as long as the aim does. Author the last
  frame as the gun at the sights: in Dev Tools put the camera on **Eyes**
  (Weapons tab, Animate) and switch on **Centre mark** on the panel on the
  3D view, then line the sights up on its dot. (One put in `ScopeIn` instead is used the
  same way; the other Scope slots are for guns with a `scope`.) `FireAim` is the shot while aimed; with
  none, no fire animation plays over the sights (the kick still moves the
  gun). `AimIn` and `AimOut` are its **sounds**, in `sounds`: an animation put
  there fails in play with "Asset type does not match requested type". Dev
  Tools asks Roblox what an id is as you add it, and says where it goes.
- **With none**, it's placed for you: the gun's sight is put on the line of
  fire, dead centre, turned so the line from the sight to the muzzle points
  straight ahead (at most 25 degrees). The sight is `ads.sight`, else an
  `AimAttachment`, `SightAttachment`, `Sight` or `AimPoint` on the model.
  With no sight, you look along the top of the gun: its muzzle in the middle
  across, its highest point just under the middle. Put an `AimAttachment`
  on the rear sight for a clean iron sight, or set `ads.offset` to place it
  by hand.
- **The arms are frozen, aimed, unless the gun has an animation for it:** held
  on the first frame of the gun's `Idle`, walking or not, faded to and from.
  An idle that breathes or sways would turn the gun off the line. So author
  that first frame with the gun held straight; what moves it then is the
  view's bob and sway, turned down. A jump or an inspect still playing is cut
  short as you aim, and neither starts while you do; a draw plays out first.
- **With an `AimIdle`** (looped), that plays while aimed instead, and an
  **`AimWalk`** while walking, at the pace of your steps. With an `Aim`
  animation too, they take over from its last frame once you are in. On a gun
  placed by its sight, the sight stays on the line whatever they do.
- **An optic from the gunsmith** (docs/ATTACHMENTS.md) is always placed by
  its sight: the gun turned by its own axes (its `Optic` point: barrel
  straight ahead, top up) and the sight brought to the optic's `eyeRelief`
  in front of the eye (1.1 studs if it has none).

`scope_debug` (console) says which it is doing: which animation it found
(`Aim`, `ADS` or `ScopeIn`), whether it's going in, held or coming out, and
whether it loaded; or that the gun is being placed by its sight.

## Shells

A weapon can throw its **spent shells**: on each shot, on each reload, or
both. They're little physical parts that bounce off the world and lie there
a while. Every screen throws its own, from the gun in each shooter's hands,
so they cost the server and the network nothing.

```lua
shells = {
	fire = { marker = "Eject" },              -- each shot, when the Fire (FireAim, ScopeFire) animation reaches "Eject"
	reload = { marker = "Dump", count = 6 },  -- a revolver: six, when the Reload animation reaches "Dump"
	model = "RifleCasing",                    -- a Model or part at the ReplicatedStorage root; sv_shell_model's when left out; false: a brass cylinder
	color = Color3.fromRGB(205, 165, 75), size = 0.22,
	speed = 8,        -- studs/s they leave at
	spin = 6,         -- turns a second, end over end (0: none)
	life = 20,        -- seconds they lie there
	fade = 1.5,       -- the last of those spent fading out
	sound = "shell_drop",  -- a tink as one first lands: a sound key or an asset id; left out, sv_shell_sound's; false: none
},
```

**`fire` and `reload`:**
- **`true`** throws one at once: as the shot fires, or as the reload starts.
- **A table** says more:
  - **`marker`**: the **animation event** that throws them. In the
    Animation Editor, right-click the timeline and choose Add Animation
    Event (a KeyframeMarker); a named keyframe works too.
  - **`count`**: how many each time.
  - **`delay`**: seconds after, used when there's no marker.
- **Either, both, or neither.**

**Every shot throws its shell**, whether or not an animation is there to do
it. Aimed down the sights with no `FireAim`, no fire animation plays, so there
is no event: the shell comes out all the same, as long after the shot as the
event last came. The same goes for an animation that turns out not to have the
event.

**Where they come from:** an Attachment named `ShellEject` on the weapon's
model. They fly along its yellow arrow (its Axis), a little up, plus the
shooter's own speed. Without one, they come out of the gun's right side.

**How they leave:** lying along the barrel (the gun's `MuzzleAttachment` says
which way that is), neck forward, and flung out end over end at `spin` turns a
second. The model's longest side is its length. If the neck comes out at the
back, give the model the attribute `ForwardAxis` (`"X"`, `"-X"`, `"Y"`,
`"-Y"`, `"Z"` or `"-Z"`): the way its neck points.

**Whose gun:**
- **In first person:** the viewmodel's gun.
- **In third person, and for everyone else:** the gun in the body's hands.
  Other people's are not thrown past 120 studs, where nobody would see them.

They don't hit anyone's body, a dropped weapon, a ragdoll or each other
(`GlacierShells`), and your movement, camera, crosshair and aim assist
never see them: they live in `workspace.BulletFX.Shells`, which all of
those leave out (a colliding part is hit by casts whatever its CanQuery
says).

**How they fall:** each is thrown as a small invisible box with a casing's
outline (at least 0.08 studs a side), brass's weight and grip and little
bounce, with the model riding on it weightless. A casing thrown as itself
is too small for Roblox's physics: it stood on its tip, spun and crawled
about. Once it's all but down its spin dies away, and it's put to sleep
when it comes to rest, or 2.5 seconds after it left the gun if it's still
only creeping.

**The tink as one lands:** the first time a shell hits the world (not a
body, and not a part that doesn't collide), it plays `sv_shell_sound`:
`shell_drop`, one of seven brass sounds at random, at a slightly random
pitch. A weapon's `shells.sound` names another sound key or an asset id;
`false` keeps its shells silent. `sv_shell_sound ""` silences every gun
that doesn't name its own.

A shell that has all but stopped is anchored and stops colliding, so one
lying on the floor costs the physics nothing; over its last `fade`
seconds it fades out. At most `cl_shells_max` (120) lie around at once, the
oldest going first. `cl_shells 0` turns them
off.

**In Dev Tools** (Weapons tab, **Bullet, shells, flash & scope**):
- **When:** pick never, on each shot, on each reload, or both.
- **Which event:** the events found in its Fire, ScopeFire and Reload
  animations are listed to pick from, or type a name. A count and a delay
  sit alongside.
- **Look:** use the selected model (copied into the pack's Assets) or the
  brass cylinder, plus colour (a colour picker), size, speed, spin and how
  long they lie.
- **Landing sound:** type a sound key or an id (a bare number gets
  `rbxassetid://`); blank is the game's (`shell_drop`). **None** keeps them
  silent.

### Magazine drop

On reload, a copy of the gun's magazine falls from wherever it is in the
gun at that moment, and lies and settles with the shells:

```lua
magDrop = {
	marker = "MagOut",   -- when the Reload animation reaches this event;
	                     -- left out: as the reload finishes
	part = "Magazine",   -- the mag in the weapon's model (a Model or a part,
	                     -- by name); left out: found by itself
	speed = 1.5,         -- studs/s it's pushed down as it leaves
	tumble = 5,          -- radians/s it turns end over end as it falls
	                     -- (0: straight down)
	life = 20, fade = 1.5,
},
-- or magDrop = true: all of it by default
```

- **Found by itself:** a moving part's joint named `Mag...` (the part it
  moves, or the mag Model that part heads), else the biggest Model or part
  named like a mag (mag, magazine, clip, drum; not a release, catch, well,
  button, lever or magnifier). If that misses, name it with `part`.
- **The copy:** taken whole (a mag Model with its rounds and all), its
  joints, sounds and effects left off; it falls with the gun's velocity
  plus `speed` downwards and a little tumble, on a box the shape of its
  outline, as shells do.
- **Lying down:** it turns end over end as it falls (`tumble`), so it
  lands at a slant; one that still comes to rest standing on its end
  (within about 35 degrees of upright) is pushed over, twice at most.
- **The mag in the gun** isn't hidden: it stays as the animation has it.
- **Everyone sees it:** your own from the gun you see (first or third
  person), anyone else's from the gun in their hands, after their reload
  time when there's no event.
- `cl_magdrop 0` turns it off ("Dropped magazines" in Settings). It counts
  towards `cl_shells_max`.

**The round you see in the gun** -- a rocket in an RPG's tube, an arrow on
a bow -- is hidden once it is fired and back in as the reload loads the
next one:

```lua
loadedRound = {
	part = "Rocket",     -- the round in the weapon's model: a part or Model, by name
	marker = "RoundIn",  -- the reload animation's event where it is back in;
	                     -- left out: when the reload finishes
},
-- or loadedRound = "Rocket"
```

- **When:** hidden while the magazine is empty -- from the shot that
  empties it -- until the reload reaches `marker` (in `Reload`,
  `ReloadEmpty`, `ReloadStart` or `ReloadShell`), or finishes.
- **Everyone sees it:** yours in the viewmodel and on your body, by your
  own magazine; other players' and NPCs' by the server, which keeps
  `RoundLoaded` on the gun in their hands, and their reload's event as
  your screen plays it.
- **The animations** still move it as they like: Fire can push the rocket
  out of the tube, Reload bring the next one in; this only hides it
  between the two.
- In Dev Tools: Weapons > Stats, `loadedRound.part` and
  `loadedRound.marker`.

**Animation events in Dev Tools** (shells and the mag drop alike) come
from the published animation, read once a session, and from the Animation
Editor's own saves of the weapon's rig (`ServerStorage.RBX_ANIMSAVES`,
`<weapon>Anim`, a save named like the animation: "glock reload"). After
publishing over an animation, press **Re-read events**. An event only in
the save is marked "saved": publish it for the game to reach it. An event
the weapon waits for that isn't found shows as "(not found)".

**In Dev Tools** (same section, **Magazine drop**): switch it on, pick the
Reload animation's event to drop at (or as the reload finishes), and pick
the mag from the gun's models and mag-named parts, or select it and press
**Use selected part**; **Find it by itself** goes back to finding it.

## Muzzle flash

Every gun flashes at its `MuzzleAttachment` (at its handle without one) on
every screen: yours from the gun you see (the viewmodel's in first person,
your body's in third), everyone else's from the gun in their hands. A
blade, and a weapon whose shot is a thrown or flying thing, doesn't unless
it has a `muzzleFlash` table. It's drawn on each screen, so it costs the
server and the network nothing (`Player/MuzzleFlash`).

```lua
muzzleFlash = {
	color = Color3.fromRGB(255, 196, 120),
	style = "shotgun", -- pistol, smg, rifle, lmg, shotgun, sniper, heavy, energy; left out: by its class
	size = 1,          -- times its style's
	jet = 1,           -- times its style's flame out of the barrel (0: none)
	side = 1,          -- times the flame out of its sides
	sparks = 1,        -- times its style's sparks
	gas = 1,           -- times its style's smoke
	dust = 1,          -- times the dust its blast raises (0 or false: none)
	time = 0.05,       -- seconds the flash and its light last
	light = 10,        -- its light's reach, studs (0: no light)
	brightness = 4,
	smoke = true,      -- a wisp of smoke after each shot
	chance = 1,        -- of a shot flashing (0..1)
	texture = "rbxassetid://...",  -- the core image
	star = "rbxassetid://...",     -- the spiky flare over it (false: none)
},
muzzleFlash = false,   -- none
```

**Your own design:** put ParticleEmitters (and lights) inside the gun
model's `MuzzleAttachment`. They become the flash: each emitter emits its
`EmitCount` attribute (1 when unset) per shot, and each light comes on for
`time`.

Looking through a scope that hides the gun, only the light flashes.

**Its style** (`WeaponFX.STYLES`) is how that kind of gun flashes: a
shotgun throws a long flame, a dozen sparks and thick smoke, a rifle a
short one with flame out of both sides of the brake. It goes by
`ammoType`; more than one pellet is a shotgun, a pistol that hits for 70 or
more is `heavy`, and a charge gun is `energy`. An upgraded gun (one with an
`fxColor`) and a charge gun crackle with lightning in their colour. A
charge gun crackles while it charges too, more the fuller it is, on the
screen of whoever holds it. The flame, sparks and lightning are the extra
effects `cl_weaponfx` turns off.

**In Dev Tools** (Weapons tab, **Bullet, shells, flash & scope**): on or
off, a colour, its style, the numbers above, and the two images.

## Dust from big guns

A powerful gun's blast lifts the dust off the ground round whoever fires
it: a skirt of it driven outward, grit hopping, and a haze that rises and
hangs for a few seconds (`Player/MuzzleDust`). Indoors it is shaken off
walls close by and trickles from the ceiling. Everyone sees everyone's, and
each screen draws its own, so nothing goes over the network.

How much depends on:

- **The gun:** its style's `dust` in `WeaponFX.STYLES`, 1 for a sniper
  rifle, 1.2 for a charge gun, 0.9 for a hand cannon, 0.65 for a shotgun,
  0.4 for an LMG, 0.22 for a rifle (0.6 when it hits for 50 or more), none
  for a pistol or an SMG. A rocket launcher raises 1.3, behind it. A
  weapon's `muzzleFlash.dust` is times that.
- **How near the ground:** crouched raises more, over 10 studs up nothing.
- **The ground:** `ImpactEffects.Dust` has each surface's colour and how
  `much` it gives. Sand and dirt give most, glass next to none.
- **The weather:** out in the rain, or over water, it is a spray that
  falls back, not dust.

A long burst builds it up and levels off. Your own is drawn thinner so you
can see out of it, and thinner again when zoomed in. `cl_muzzledust` (Settings
> Dust from big guns) is how much of it you see, 0 for none.

## The painted pictures

The effects' own pictures are painted by `tools/make_weaponfx_textures.py`
into `assets/weaponfx`. Eight are flipbooks, 1024x1024 with the frames in a
grid, which is the size Roblox asks of a flipbook:

| Picture | Frames | Used for |
|---|---|---|
| `flash`, `jet` | 2x2, one picked a shot | the burst at the muzzle, the flame out of it, a rocket's motor |
| `puff` | 4x4, played once | gun smoke, dust haze, a rocket's trail, a blast's smoke |
| `haze` | 2x2, one picked a puff | the dust a big gun raises |
| `burst` | 4x4, played once | dust kicked off a surface, and along the ground from a blast |
| `blood`, `splash` | 4x4, played once | bodies, water |
| `arcs` | 4x4, looping | lightning on upgraded and charge guns, and where their rounds land |
| `ring`, `spark`, `chip`, `splinter`, `shard`, `leaf` | still | shock rings, sparks, and bits of what was hit |
| `hole_stone`, `hole_metal`, `hole_wood`, `hole_glass` | still | bullet holes |

Upload them (Asset Manager, Bulk Import) and put each id by its name in
`ReplicatedStorage.GlacierModules.WeaponFXImages`. One left at 0 keeps
Roblox's stock picture, and what only suits the painted one (its size, how
long it lasts) stays off until its id is in. How each is cut up and played
is `WeaponFX.SHEETS`. A device short of memory shows flipbooks as stills:
Roblox does that by itself.

`python3 tools/make_weaponfx_textures.py --examples DIR` draws a moving
example of them all.

## Barrel heat

Every shot warms the gun that fired it, on each screen (Player/BarrelHeat;
nothing goes over the network). After a sustained burst, a thin strand of
smoke curls off the muzzle once the trigger is let go (`cl_barrel_smoke`,
`Player/BarrelSmoke`) and rises: points let go at the muzzle float up on their
own (lift, drag, a sway that grows as they climb) and thin as they age, with
one smooth soft-edged line drawn through them all, so it curls up off the
barrel and is left hanging, drawn out fainter, where the gun moved. Longer and
thicker the hotter the gun got, and on game time (`host_timescale`). It needs
no picture. `cl_barrel_smoke_trail 0` puffs particles up from it instead. And its barrel glows (`cl_barrel_glow`,
`Player/BarrelGlow`): brightest at the muzzle, fading back along the gun from
nearly white through orange and red to its own colour, further back the hotter
it is. Any gun does, fired enough: an LMG in one belt, a rifle in two or three
magazines, a pistol hardly.

```lua
barrelGlow = false,           -- never
barrelGlow = "Shroud",        -- only the parts with this name; or a list of names
heat = { perShot = 0.06, cool = 0.22, glowRate = 0.2, glowCool = 0.06 },  -- all optional
```

Left out (or true) it is whatever is round the barrel: the pieces the line
back from the `MuzzleAttachment` goes through, so nothing has to be named, and
a gun that is one mesh works too. A part with a `BarrelGlow` attribute set true
glows as well. It all shines by itself, so it shows in the dark: over each
piece, any camo and all, a see-through Neon copy of it, as hot as that piece is
(welded to it, kept out of the gun, so the gun itself is never touched); a soft
strip of light along the barrel for the fade, all there is on a gun of one mesh;
and a small light on what is near. `perShot` is the
heat a shot adds (smoke shows past 0.25), `cool` what is lost a second,
`glowRate` the share of it that goes to the glow (so it takes a long
burst), `glowCool` how fast the glow fades. The weapon lab has them under **Barrel heat**.

## Impacts

Where a shot lands, its surface throws up its own particles, each with its
own texture: dust and chips off stone, sparks off metal, splinters off
wood, shards off glass, clumps off dirt, bits of grass, sand, snow, ice, a
splash off water, lint off fabric, and blood off bodies. They're set in
one data module, `ReplicatedStorage.GlacierModules.ImpactEffects`, not per weapon:

- **`TEX`:** the images, Roblox's built-in particle textures until real
  ones go in. Swap an id there, or on any one emitter's `texture`.
- **`Surfaces`:** per surface, its emitters (count, life, speed, spread,
  size, fade, fall, drag, glow, streak, spin), and optionally its own
  bullet hole decal (`hole`, or `false` for none, as water has) and size.
  An emitter's `sheet` is the painted picture it uses once that has an id,
  `painted` what else changes with it, and `extra = true` one that
  `cl_weaponfx 0` leaves out. `holeSheet` and `holeScale` are the painted
  hole and how many times wider it is; one that would hang over an edge is
  drawn smaller.
- **`HOLES`:** what colour a hole is. It takes the colour of the part (or
  terrain) it is in, with some of what is under its face: `under` that
  colour, `share` how much shows -- bare metal through paint, pale torn
  wood, stone a little lighter than its face. A surface's `broken` says
  which of them it is (stone when left out). A picture of your own
  (`hole`, `cl_bulletHoleTexture`) keeps its own colours.
- **`Sets`:** bursts that are not a surface's: `energy` (where an upgraded
  or charge gun's round lands, in its colour), `eject` (smoke out of the
  port with a case), `backblast` (behind a rocket launcher).
- **`MATERIALS`:** which surface each `Enum.Material` is; one not listed
  is `default`.

They're pooled (`Player/ImpactFX`): one emitter set per surface, moved to
each impact and emitted, so impacts make no new parts except holes. A
weapon's `impact = { particles = 8, size = 1, holeSize = 0.25 }` scales
its own: `particles` 8 is as many as the surface says (16 twice, 0 none),
`size` their size, `holeSize` its holes (0: none). `sound = false` leaves
the sound below out: what it hits has one of its own (the Tycoon's picks). A
blade (`slot = "melee"`, or a range under 20) draws no tracer and no trail.

**Impact sounds.** Where a round lands, one of its surface's set plays at
random, a little higher or lower each time (`Player/BulletSounds`), whether
or not the particles are on. The sets are SoundKeys' `impact_concrete`,
`impact_glass`, `impact_metal`, `impact_wood`, `impact_sand`, `impact_dirt`
and `impact_flesh`; every surface is matched to the nearest
(`ImpactEffects.SOUNDS`):

| Surface | Sounds like |
|---|---|
| concrete, default (stone, brick, tile, asphalt...) | concrete |
| metal | metal |
| wood | wood |
| plastic | wood (a hollow knock) |
| glass, ice | glass |
| dirt, grass | dirt |
| sand, snow, fabric | sand (a soft thump) |
| water | `splash` |
| bodies | flesh |

`ImpactEffects.MATERIAL_SOUNDS` sets a few materials apart from their
surface: Pebble and Mud dirt, Neon and ForceField glass, Rubber, Leather,
Cardboard and Salt sand. A set never falls back to another when its ids
won't load -- flesh never sounds like dirt. A shotgun's pellets landing
together are a few sounds, not eight, and one too far off to hear isn't
played.

**When a sound is wrong:** `sound_check impact` lists every impact set's
ids, whether each loads (ok / BAD / checking) and what the key plays;
`cl_debug_impact_sounds 1` prints each impact as it happens -- what it hit,
its surface, the key and the id it played. A BAD id is one Roblox won't
load here: taken down, still in moderation, or not allowed in this
experience (its permissions on the Creator Dashboard). Every sound key's
ids are loaded as the client starts, and a sound plays once its asset has
loaded, so a first play is on time.

**Cracks and whizzes.** Someone else's round -- a player's or an NPC's --
going past your head:

- **Faster than sound** (`snd_speed`, 1125 studs/s): a CRACK, every time,
  by how near it passed: `bullet_crack_close` within 5 studs, `bullet_crack`
  (medium) within 14, `bullet_crack_far` out to 40. It is the
  round's shock wave, which leaves it at the Mach angle, so it comes from a
  point on the round's path a little before it passed nearest you -- not
  from the gun -- and it is heard as the round goes by, before the shot's
  own report (which travels at the speed of sound). As in DayZ: snap, then
  boom, the gap growing with the distance.
- **Slower than sound:** a whiz now and then, within 6 studs (7 in 10, at
  most one each 0.15 s): one of `bullet_whiz`'s, from where it passed
  nearest, louder the closer.

A flight's speed is its speed as it goes by (drag slows it, so a far round
can drop below the speed of sound and whiz); a hitscan shot's is its
weapon's `bullet.speed`. Weapons that do not say fire at `sv_bullet_speed`
(2200), faster than sound. Each is heard once a round, and your own rounds
never crack or whiz. A far crack falls back to the medium one, a close one
to the medium one, and the medium one to the whiz, if their sounds will
not load.

## Special weapons

What a weapon does besides its round (server `Specials`, drawn by every
screen's `Player/SpecialFX`), each a table on its module:

```lua
-- LIGHTNING that jumps from the body it hits to the next nearest one in
-- sight of it, `hops` times, each within `range` studs of the last and
-- doing `falloff` of the hit before (the first: `damage`, else the hit's).
chain = { hops = 4, range = 12, falloff = 0.8, damage = nil, color = { 130, 220, 255 } },

-- AN AIR BLAST in place of a round: everything in a cone `cone` degrees
-- either side of the aim, out to `range` studs and in sight of the muzzle,
-- is hit for the weapon's damage (`falloff` less at the far end) and thrown
-- `push` studs a second away (and `lift` up). Thrown first, hurt after: a
-- body it kills goes down still flying; an NPC that lives flies, can't steer
-- in the air, and staggers half a second where it lands. Your own screen
-- draws it when you fire.
blast = { cone = 25, range = 20, falloff = 0.6, push = 80, lift = 25, color = { 200, 230, 255 } },

-- A SHOCK on every body the round strikes (and every one its `chain`
-- reaches): it stands stunned for `stun` seconds -- no moving, turning or
-- attacking -- and burns for `time` seconds at `dps` a second, or `percent`
-- of its full health a second when that is more, so it stays deadly as
-- health grows. Crackles on every screen while it lasts. Works alone or
-- with a chain.
shock = { stun = 2, time = 3, dps = 300, percent = 0.3, color = { 130, 220, 255 } },
```

An NPC stunned or thrown has a `Stunned` attribute while it lasts, and
scripts can do the same: `NPC.Stun(model, seconds)`, `NPC.Stunned(model)`,
and `NPC.Push(model, velocity, stagger)` (an upward push throws it).

A splash on impact is a `projectile` with an explosion, as a rocket has.
Who can be hurt is Health's to say, as for any round: an NPC on your side
never is, and other players only with `mp_friendlyfire` or on another team.
`chain` and `shock` work on hitscan rounds, flying rounds and projectiles alike.
Zombies makes its special weapons from installed guns with these
([ZOMBIES.md](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/ZOMBIES.md), Special weapons); a gun made from one that was itself
made (an upgraded special) keeps both sets of changes.

## Settings

| Cvar | Default | |
|---|---|---|
| `sv_ballistics` | 1 | 0: every gun is hitscan again |
| `sv_bullet_speed` | 2200 | studs/s, for a weapon that does not say |
| `sv_bullet_drop` | 1 | of sv_gravity, for a weapon that does not say; 0: rounds fly straight |
| `sv_bullet_drag` | 0.2 | air drag, for a weapon that does not say: share of its speed a round loses a second; 0: none |
| `cl_bullet_trails` | 1 | a faint trail behind every round (tracer rounds always glow) |
| `cl_bullet_size` | 1 | rounds in flight drawn this many times their size |
| `cl_scope_hold` | 1 | alt fire zooms only while held (0: each press a step in, then out) |
| `cl_shells` | 1 | spent shells thrown from guns that throw them |
| `cl_shells_max` | 120 | most shells (and dropped mags) lying around at once |
| `cl_magdrop` | 1 | guns that drop their mag on reload drop a copy of it |
| `cl_shells_shootable` | 1 | rounds knock shells and dropped mags about |
| `sv_loose_push` | 1 | how hard rounds push guns and items lying loose (0: not at all) |
| `cl_muzzleflash` | 1 | guns flash at the muzzle |
| `cl_muzzleflash_light` | 1 | the flash lights up what is around it |
| `cl_weaponfx` | 1 | the extra effects: flame, sparks and lightning at the muzzle, a charge gun's crackle, and more off what is hit and blown up |
| `cl_muzzledust` | 1 | how much dust a big gun's blast raises round whoever fires it, 0..2 (0: none) |
| `cl_impactFX` | 1 | particles where shots land |
| `cl_impactParticles` | 8 | how many: 8 as each surface says, 16 twice, 0 none |
| `cl_impactBlood` | 1 | blood on hits to bodies (off: a plain puff) |
| `cl_blood` | 1 | 0: no blood at all on your screen, and bodies come down whole |
| `sv_blood` | 1 | 0: the same for everybody in the game, whatever their setting (the Tycoon) |
| `cl_bullet_impact_sounds` | 1 | a sound where rounds land, by what they hit |
| `cl_bullet_whiz` | 1 | others' rounds slower than sound going by close whiz past now and then |
| `cl_bullet_crack` | 1 | others' rounds faster than sound crack as they go by (0: they whiz) |
| `cl_debug_impact_sounds` | 0 | print each impact: what it hit, the key, the id it played |
| `sv_penetration` | 1 | 0: every bullet stops at the first thing it hits |
| `sv_penetration_scale` | 1 | every weapon's power, times this (cheat) |
| `sv_penetration_body` | 2.5 | power a body costs a round going through it |
| `sv_collateral_max` | 5 | bodies one round goes through at most; 0: every round stops in the first |
| `sv_ricochet` | 1 | 0: nothing glances off anything |
| `sv_ricochet_scale` | 1 | every weapon's ricochet chance, times this (cheat) |
| `sv_water_bullet_reach` | 6 | studs a round goes on under water, at half damage; 0: water stops it |
| `sv_flinch` | 1 | how hard a hit knocks your view; 0: off |
| `sv_tagging` | 0.55 | your speed just after a hit, as a share; 1: not slowed |
| `sv_tagging_time` | 0.4 | seconds to get your speed back |
| `cl_suppression` | 1 | how much near misses shake and drain your screen (0..2) |
| `wp_wallBlock` | 0.6 | share of the push-back from a wall at which a gun will not fire; 1: always fires |
| `vm_pushbackRotate` | 28 | degrees a gun against a wall tips down at full push |
| `vm_armclear` | 0.8 | studs a swing is moved off from your eyes, at most, when an arm would come right past them; 0: never |
| `avi_fadeoutdist` | 1 | first person with empty hands: your arms, and what is on them, start to fade this many studs from the camera, and are gone at two fifths of it; standing, walking and running they are 1.1 or more off. 0: never by how near |
| `avi_fadeoutdist_third` | 4 | the same from outside, for all of you, with `avi_nearview` on |
| `avi_nearview` | 0 | your own arms and body go see-through right at the camera, first person and third |

## From code

```lua
local BulletPath = require(game.ReplicatedStorage.GlacierModules.BulletPath)
local segments = BulletPath.Trace(origin, dir, range, stats, raycastParams, seed)
-- { from, to, mult, dist, kind = "end"|"stop"|"body"|"pierce"|"ricochet",
--   hit = RaycastResult, exit = Vector3 (pierce) }
BulletPath.Power(stats)     -- the weapon's power, scaled
BulletPath.Ricochet(stats)  -- its ricochet settings, or nil
```

A flying round, a step at a time:

```lua
local f = BulletPath.NewFlight(origin, dir * speed, stats, raycastParams, seed)
while not f.done do
	local segments = BulletPath.StepFlight(f, gravity)   -- this step's stretches, Trace's shape
end
BulletPath.Ballistic(stats)   -- whether it flies
BulletPath.BulletOf(stats)    -- speed, drop, life
```

A shot from something that is not a player, such as an NPC's rifle
(`Registry.WeaponServer.ShootFrom`), follows the same path.
Nobody predicts it, so its ricochets roll from a fresh seed.
