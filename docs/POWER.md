# Power grids

Every region can name the **power grid** it is on (`Power_Grid`, a code
such as `B` or `Lab-2`). Every region with the same code is on the same
grid: when that grid loses power, all of them go dark at once, wherever
they are on the map. A region inside another is on its parent's grid unless
it sets its own. A place on no grid always has power.

## What a grid's power depends on

| | |
|---|---|
| **Breakers** (`PowerBreaker` tag) | Every breaker on a grid must be on. Throw one and the grid is cut. |
| **Generators** (`PowerSource` tag) | If a grid has any, at least one must be running. A grid with none is fed from outside and is simply on. |
| **A script** | `Glacier.SetPower(grid, false)` cuts it, `true` holds it on, `nil` hands it back to its switches. |

A switch is on the grid its `PowerGrid` attribute names, or else the grid
of the region it stands in -- so a breaker panel in a corridor can switch a
lab three rooms away.

Both kinds of switch are usable: a press throws a breaker ("Switch on" /
"Switch off") or starts and stops a generator ("Start" / "Stop");
`PowerVerbs` changes the words, `PowerUse = false` leaves it to scripts.
A switch with `PowerBroken = true` feeds nothing; while broken its prompt
says "Repair", and a press mends it if the player has what `PowerRepair`
names (`"Circuit"`, `"Wire x2, Tape"`) -- used up, as `UseConsumes` would.
Left without `PowerRepair`, only a script mends it.

Switches keep their state in the world's save (on, off, broken), unless the
map sets `SaveState = false` on them. Grids a script set are kept too.

## What losing power does

To everything on the grid -- by its `PowerGrid` attribute (on it or an
ancestor), else by the region it is in:

| | |
|---|---|
| **Lights** | Every `Light` goes out, and the Neon part holding it goes dull. Lights carried, worn or driven (a flashlight, a car's headlights, an NPC's lamp) are left alone; so is any with `PowerIgnore = true`. |
| **Emergency lights** | The `EmergencyLight` tag (or `PowerEmergency = true`) on a light, its part or a model above: it comes on in a blackout and goes out when the power is back. |
| **`NeedsPower`** | On a door, a call button, a keycard reader, anything Usable: a press is refused with "No power" (or its `PowerDeniedText`), and the prompt says so before you press. On a `Trigger`: it does nothing (a laser fence, an electrified floor). On a `Mover`: it stops where it is, on every screen, and carries on from there when the power is back -- a lift stuck between floors. |
| **`PowerHide`** | A part with it goes invisible and stops colliding: a laser beam, a hologram, a force field. |
| **The place** | Players in a dead region see it darker on their own screen: ambient light, the sun and exposure turned down by the region's `Power_Dark` (0 to 1, 0.7 when not set), faded like any change of region. |
| **Sound** | Everyone standing on the grid hears it go (`power_down`) and come back (`power_up`). A switch thrown plays `power_switch`. Placeholders in `SoundKeys`, to be swapped. |

A refused press on a door also plays the door's locked sound.

## In Studio

- **Regions tab**: the **Power** group has `Power_Grid` and `Power_Dark`.
- **Tag tab**: **Power breaker**, **Power source** and **Emergency light**,
  each with its attributes. `NeedsPower` and `PowerGrid` are on the Usable,
  Mover and Trigger tags.
- **Scene panel**: the **Power grids** switch draws each region's grid code
  on its box (one colour per code, so two regions on a grid match), labels
  every breaker, generator and emergency light with its grid and state,
  and adds "needs power" to doors, buttons and triggers -- with a warning
  when one is on no grid.

## From code

```lua
local G = ctx.Glacier

G.PowerOn("B")                      -- is grid B on? (either side)
G.GridOf(door)                      -- the grid a thing (or a Vector3) is on
G.SetPower("B", false)              -- a blackout (server); nil hands it back
G.On("PowerChanged", function(grid, on) ... end)   -- server

-- Switches are attributes, so a script throws or breaks one directly:
breaker:SetAttribute("PowerOn", false)
generator:SetAttribute("PowerBroken", true)
```

`ReplicatedStorage.GlacierModules.Power` has `GridAt(point)`, `GridOf(inst)`,
`IsOn(grid)`, `Blocked(inst)` and `Changed` (grid, on) on both sides. Each
grid's state is a BoolValue named after it in `ReplicatedStorage.GlacierContent.PowerGrids`.

## Console

| | |
|---|---|
| `power_list` | every grid: on or off, why, and how many regions, switches, lights and powered movers are on it |
| `power_set <grid> on\|off\|auto` | hold a grid on, cut it, or hand it back to its switches (cheat) |
| `power_rescan` | find every grid, switch, light and powered mover again, after moving regions about (cheat) |

## On Dev_Baseplate

**PowerDemo**, south of the spawns (around x -40 to 50, z -270 to -240):

- Rooms **A** and **B** and the **laser corridor** between them are three
  regions on grid **DEV-A**. One breaker outside cuts all three: the lamps
  go out, red emergency lamps come on, the powered door to room A refuses
  to open, the lift in room B stops where it is, and the laser fence in the
  corridor goes off (beams gone, no harm).
- Room **C** is on grid **DEV-B**, fed by two generators outside. Stop
  generator 1 and it goes dark; generator 2 is broken and is mended with a
  Circuit (an Entropy Station item, so load that pack to try it).
