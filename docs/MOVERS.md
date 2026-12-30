# Movers, doors, lifts, conveyors and triggers

## Movers

Tag a Part or a Model **`Mover`** and it moves on a path from where it was
placed (its home). Every screen draws it in the same place at the same
moment, and **whoever stands on it is carried**: moved and turned with it,
and keeping its motion when they jump off: their own speed (measured
against the floor while on it) plus the floor's, times `mv_carryScale` --
1.2 by default, a little more than the floor gave, so leaving a moving
platform feels like a launch (1: exactly the floor's; 0: none). A jump off
a rising lift goes higher; a sprint the platform's way carries both.

| Attribute | |
|-----------|---|
| `MoverMode` | `loop`: there and back forever. `toggle`: sits at an end until used or called (doors, lifts). `spin`: turns round its own up axis. |
| `MoverOffset` | Vector3, studs, in its own space: where the far end is (0, 10, 0 is ten studs up) |
| `MoverTurn` | Vector3, degrees it has turned at the far end, about its pivot. A swinging door: 0, 90, 0 on a Model whose pivot is on the hinge. |
| `MoverTime` | seconds from one end to the other (3) |
| `MoverWait` | loop: seconds held at each end (1) |
| `MoverSpin` | spin: degrees a second (30) |
| `MoverEase` | false: a steady speed; otherwise it eases in and out |
| `MoverUse` | toggle: false means it can't be used directly, only by call buttons or a script |
| `MoverVerbs` | toggle: the prompt's verb out, then back: `Open,Close` (default), `Go up,Go down` |
| `SaveState` | toggle: the world's save keeps the end it was left at |

Its parts are anchored for it. It slows with `host_timescale`.

**From code** (server): `G.MoverSet(x, 0 or 1)`, `G.MoverToggle(x)`,
`G.MoverAt(x)` (0 home .. 1 far end). `mover_list` lists them.

### Doors and lifts

A door is a toggle mover: used, it opens; used again, it closes. Turn it
back halfway and it goes back in half the time. A keycard door is the same
plus the usual `UseRequires = "Keycard"`.

A **call button** is any Usable (`GlacierUse`) that names a mover, with
either:

- a `CallMover` attribute holding the mover's name (the nearest mover of
  that name is used: beside the button first, then further out), or
- an ObjectValue child named `Mover` pointing at it.

Using it sends the mover to `MoverGoTo` (0 home, 1 the far end), or to its
other end when that is left out. A lift usually has one button at each
floor, `MoverGoTo` 0 below and 1 above.

### Locked from one side

A door you can only open from inside until someone has, as in a facility
where the far side of a door is the way back:

| Attribute | |
|-----------|---|
| `MoverLocked` | true: it does not open |
| `MoverUnlockSide` | `front` or `back`: the side it can be unlocked from. From there the prompt says **Unlock**, and a press unlocks it; after that it opens from both sides like any door. From the other side it says **Locked**, and a press is refused. Left out: locked from both sides, for a button or a script. |
| `MoverLockedText` | what a press from the locked side is told ("Locked -- it opens from the other side") |

Front and back are the two sides of its doorway, across its thinnest flat
side. Don't work them out: select the door, put the camera on the side it
should unlock from, and press **Lock: unlock here** (Dev Tools, Tag tab,
CREATE). Add `SaveState` and an unlocked door stays unlocked.

A **security console** is a call button with `MoverUnlock = true`: using it
unlocks the door (and with `MoverGoTo`, opens it). A call button without it
does nothing to a locked door. From code: `G.MoverLock(door, false)`.

**Your own door model**: any Model works. Select it, press **Make door**
(it slides its own width along its wide side; set `MoverOffset` to change
that, or `MoverTurn` with the pivot on the hinge to swing it), then stand
the camera inside and press **Lock: unlock here**.

### Doors that remember

`SaveState = true` on a toggle mover keeps the end it was left at in the
world's save: a door left open is open when the server next starts. It is
kept under `SaveId` if it has one, otherwise under its place in the world
(`Workspace.Map.Wing.Door3`). Two things with the same name in the same
place need a `SaveId` each; the output warns if they share one.

The same works for **any Usable**: `SaveState = true` and
`SaveAttributes = "On"` (a comma list) keep those attributes. When they
come back, its Behavior's `server.OnRestore(ctx)` runs, to make it look the
part. Dev_Baseplate's light switch (PropsDemo) is the example.

### Door sounds

A toggle mover makes a sound as it starts to open (`door_open`), as it
starts to close (`door_close`), when it is shut (`door_shut`), when a use is
refused -- locked, no keycard, no power (`door_locked`) -- and when it is
unlocked or locked (`door_unlock`, `door_lock`). Those are keys in
`ReplicatedStorage.GlacierModules.SoundKeys`, with Roblox's built-in sounds as
**placeholders**: swap the ids there and every door changes.

One door can use other keys: `MoverSoundOpen`, `MoverSoundClose`,
`MoverSoundShut`, `MoverSoundLocked`, `MoverSoundUnlock`, `MoverSoundLock`
name a SoundKeys key, or `"none"` for silence. `MoverSoundStop` (no default)
plays whenever it arrives at either end -- a lift's clunk. `MoverSounds =
false` silences the lot. A card reader or call button that refuses a press
plays its own `MoverSoundLocked`, or the door's.

A key has to be in SoundKeys, because the wire only carries keys the game
knows: the engine's, or a pack's own `Sounds` module (docs/PACKS.md,
Sounds) -- Dev Tools' Code tab adds one there for you. A pack can also
replace the door placeholders for everyone while it is installed
(`door_open = { ..., replaces = true }`).

### Doors that need power

`NeedsPower = true` on a door or lift: while its power grid is off it
refuses to be used ("No power"), and a moving one stops where it is until
the power is back. See [POWER.md](POWER.md).


## Conveyors and slides

Tag a part **`Conveyor`** and it carries whoever stands on it the way its
**front** faces, along its surface if it slopes. Dev Tools' **Conveyor** and
**Slide** buttons (Tag tab, Create) make one where you look, or of the parts
you picked. While the panel is open an orange arrow stands over each, the
way it runs, and the debug view's Conveyors layer draws arrows all along it,
with its speed.

| Attribute | |
|-----------|---|
| `Speed` | studs a second (8). Under 0 it runs backwards. |
| `Slide` | true: a slide (below) |
| `Enabled` | false: it stands still |

**On a conveyor you're in full control**: walk, run, crouch, jump and shoot
as on any floor. Its pace is on top of yours, so running its way is quicker
and running against it slower, and standing on it you stand still. Step on
or off and the difference is run off, not jerked away; jump off and you
take it with you, times `mv_carryScale` as off a mover. It never pushes you
into a wall. A part a script gave a velocity (`AssemblyLinearVelocity` on
an anchored part, Roblox's own way to make a conveyor) carries you as well.

**On a slide** (`Slide` true) you go prone and slip along it at `Speed`,
whatever it's made of: the keys only lean you left and right, and there's
no jumping or getting up. You can shoot. At the end you get up by yourself
(hold crouch to stay low). It holds you even where it's steeper than a
floor could be, up to about 70 degrees, so a chute can be put together of
several parts, each facing on to the next; end one in a lip that slopes up
and it throws you off. Into deep water, you swim.

NPCs are carried too (they don't lie down), and so are loose things: a
dropped gun goes along.

## Triggers

Tag a Part **`Trigger`**: its box runs code while someone is in it. It is
invisible in play unless `TriggerVisible` is set.

| Attribute | |
|-----------|---|
| `TriggerFor` | `players` (default), `npcs`, `all` |
| `TriggerEnabled` | false: nothing happens (a script can turn it on) |
| `TriggerOnce` | true: the first one in sets it off, then it is spent |
| `HurtPerSecond` | a hazard: health taken each second inside, in whole points |
| `HurtCause` | what the kill feed says killed them (`hazard`) |
| `TriggerMessage` | told to a player as they come in |
| `TriggerUpsideDown` | which way up the player who comes in is from then on: `on` (upside down), `off` (the right way up again), `flip` (the other way from now), `inside` (upside down while they are in it, and back as they leave). See below |
| `TriggerVisible` | true: keep its look in play |

Its **Behavior** module's hooks:

```lua
return {
	server = {
		OnEnter = function(ctx) end,   -- ctx.who, ctx.player (nil for an NPC), ctx.npc, ctx.instance, ctx.Glacier
		OnStay  = function(ctx) end,   -- each step inside; ctx.dt
		OnLeave = function(ctx) end,   -- they left, or died
	},
	client = {
		OnEnter = function(ctx) end,   -- on the player's own screen only: a tint, a sound
		OnLeave = function(ctx) end,
	},
}
```

Inside means the middle of their body is in the box, as it is rotated.
`trigger_list` shows every trigger and who is in it.

**From a pack**, without a Behavior in each: `Glacier.On("Triggered",
fn(trigger, who, hook, kind, dt))` hears every trigger -- `hook` is
`OnEnter`, `OnStay` (each step) or `OnLeave`, `who` a Player or an NPC's
model, `kind` `player` or `npc`. Zombies' traps are triggers this way: the
mode turns `TriggerEnabled` on while a trap runs and kills what it hears
about.

## Upside down

As above, so below: a player whose gravity pulls them up. They fall to the
ceiling, stand on it, and walk, run, jump, crouch, slide, surf, climb and swim
there just as they do on a floor. Their view and their body roll over with
them, left stays left, and everyone sees them on their head, with their hit
boxes to match. All of it is off until something turns it on:

| | Who |
|---|---|
| `sv_upsidedown 1` | everybody. A cheat, and the server's to set |
| `TriggerUpsideDown` on a trigger | whoever walks in, until they die: `on`, `off`, `flip` or `inside` |
| `Glacier.SetUpsideDown(player, true)` | one player, from a script on the server. `false` is the right way up, whatever `sv_upsidedown` says; `nil` is as it says. With `true` after it, `Glacier.SetUpsideDown(player, true, true)`, only until they die |
| `upsidedown [on\|off\|flip\|default] [who]` | the console (a cheat, the server's) |
| Mod menu | **Upside Down** in Main Mods, on a player's own page, and for All Players |

**Up in one place, down in another.** One trigger with `on` and one with
`off`: no code. The `off` one has to be somewhere they can reach from the
ceiling, so put it up there. For a room, a shaft or a corridor where it is
always so, one trigger with `inside` round all of it.
(`Glacier.IsUpsideDown(player)` says which way up somebody is, on either side.)

- **Whose word it is.** The server's alone. It is an attribute on the player
  (`UpsideDown`) that a player's own screen cannot change for anybody, and a
  body sent in on its head by somebody the server has the right way up is put
  on its feet before anyone sees it.
- **What stays as it was:** bullets, grenades, dropped guns, shells, cars and
  NPCs. A grenade thrown from the ceiling falls to the floor. NPCs stay on
  the floor and cannot come up after them.
- **A sky has no floor.** Turned over with nothing overhead, a player falls
  up, and is dead 700 studs over the last ceiling they stood on. Put a roof
  over it (glass will do).
- In a car they are the right way up until they get out.

`WorldDemo` on Dev_Baseplate has a room for it: **AS ABOVE, SO BELOW**.

## Death barriers

Tag a Part **`DeathBarrier`** (or a Model or Folder: every part of it) and
whoever touches it dies, at once: under a map, at the bottom of a pit, a pool
of lava. It is not solid, and invisible in play unless `BarrierVisible` is set.

| Attribute | |
|-----------|---|
| `BarrierFor` | `all` (default), `players`, `npcs` |
| `BarrierEnabled` | false: harmless (a script can turn it on) |
| `BarrierVisible` | true: keep its look in play |
| `BarrierCause` | what the kill feed says killed them (`death barrier`) |

- Armour, a shield, or being down makes no difference, and nobody is credited.
  God mode is spared.
- An NPC counts as dead, so a Zombies round still ends; it earns no points.
  Second Wind brings a player back at a spawn, not in there again.
- A vehicle that touches one is destroyed, and whoever is in it dies.
- Touching is any part of the body, feet included, unlike a trigger. Someone
  falling fast is caught on the way through, but give one under a long drop a
  few studs anyway.
- NPCs route round one that kills them.

`barrier_list` shows every one. Both Dev_Baseplate and the Depot have one under
the whole map (`DeathBarrier_Under`).

## Making them in Studio

Glacier Dev Tools, **Tag** tab, **CREATE**:

| Button | Makes |
|--------|-------|
| New trigger | an 8-stud trigger box in front of the camera, with its Behavior open |
| Death barrier | a slab in front of the camera, or the selected parts, into death barriers |
| Make door | the selection into a sliding door: its width to one side, `SaveState` on |
| Make lift | the selection into a lift that goes 12 studs up |
| Add call button | a button beside the selected mover that calls it |

Each is one undo step. The Tag tab edits everything after.

**The scene's own panel** -- bottom left of the 3D view, there whether
Dev Tools is open or not -- switches the debug view and the tag labels on
and off, and each kind of drawing on its own (Movers, Door locks, Call
buttons, Triggers, Death barriers, Ladders, Water, Saved state; the colour by each is its
legend). Click GLACIER to fold it to one line. **Debug: on** beside Labels
at the top of the Tag tab does the same, and so does the "Glacier: debug
view" shortcut (File > Advanced > Customize Shortcuts). All of it is
remembered. The debug view draws each mover's path and a ghost
where it ends up (yellow), a spin's circle, a locked door's unlock side
(green) and locked side (red), each call button's line to what it calls
(cyan; red text when it names nothing), trigger boxes (orange) with what
they do, death barriers (red), ladders' climb faces, water volumes, and what each saved thing is
saved as -- two things sharing a save id in red. The tag labels come on
with it.

## On Dev_Baseplate

- **MoversDemo** (south-west of the spawns): a lift with a call button at
  each floor, a shuttle between two pads, a platform up to a ledge, a
  carousel, a sliding door that remembers, and a locked room: in by its
  north door, and its east door only unlocks from inside.
- **WorldDemo** (south-east): a radiation field that hurts, a trigger that
  greets you (and tints your screen), the Moon Yard (gravity 0.16), a
  near-zero-gravity room (0.05), a vented room with no air, a freezer (-20
  degrees), a boiler room (55) and a pool of lava that is a death barrier.
  And **AS ABOVE, SO BELOW**: step on UP and you are on the ceiling, with
  steps and a box to climb there; DOWN is up there with you. The column
  marked ONLY IN HERE holds you up while you are in it.
- **PowerDemo** (further south): rooms on power grids, a breaker, two
  generators, a powered door and lift, a laser fence. See
  [POWER.md](POWER.md).
