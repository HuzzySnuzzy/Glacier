# Movers, doors, lifts and triggers

## Movers

Tag a Part or a Model **`Mover`** and it moves on a path from where it was
placed (its home). Every screen draws it in the same place at the same
moment, and **whoever stands on it is carried**: moved and turned with it,
and keeping its motion when they jump off.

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

## Making them in Studio

Glacier Dev Tools, **Tag** tab, **CREATE**:

| Button | Makes |
|--------|-------|
| New trigger | an 8-stud trigger box in front of the camera, with its Behavior open |
| Make door | the selection into a sliding door: its width to one side, `SaveState` on |
| Make lift | the selection into a lift that goes 12 studs up |
| Add call button | a button beside the selected mover that calls it |

Each is one undo step. The Tag tab edits everything after.

## On Dev_Baseplate

- **MoversDemo** (south-west of the spawns): a lift with a call button at
  each floor, a shuttle between two pads, a platform up to a ledge, a
  carousel, and a sliding door that remembers.
- **WorldDemo** (south-east): a radiation field that hurts, a trigger that
  greets you (and tints your screen), the Moon Yard (gravity 0.16), a
  near-zero-gravity room (0.05), and a vented room with no air.
