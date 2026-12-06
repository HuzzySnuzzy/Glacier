# Controllers and aim assist

A gamepad works with no setup: plug it in and touch it. Whichever you used
last — keyboard and mouse, or the pad — is the one in charge, so switching is
just picking the other one up.

## Default layout

| Button | On foot | Driving |
| --- | --- | --- |
| Left stick | move (part way over = part speed) | steer |
| Right stick | look | look |
| RT | fire (`+attack`) | throttle (by trigger travel) |
| LT | aim / alt fire (`+attack2`) | brake (by trigger travel) |
| A | jump | handbrake |
| B | crouch | |
| X | reload | |
| Y | use | get out |
| RB / LB | next / previous weapon | |
| L3 | sprint (click; lasts until you stop) | |
| R3 | prone | |
| D-pad up / down / left / right | scores / drop / inspect / third person | |
| View (Back) | menu | |

Start stays with Roblox, which keeps it for its own menu.

The buttons are ordinary binds. Rebind them in **Options → Controls** (press
the row, then the button) or in the console: `bind buttony +use`. Names are
Roblox's (`buttona`, `buttonr2`, `dpadup`), and the console also takes the
printed ones: `rt`, `lt`, `rb`, `lb`, `l3`, `r3`, `start`, `select`.
A profile saved before controllers were supported gets this layout on every
button it has not used.

In menus the first button is selected when the menu opens; the d-pad moves,
A presses, B backs out of Options, LB / RB change tab, and left / right on the
d-pad move a slider.

## Settings (Options → Controller)

| cvar | default | |
| --- | --- | --- |
| `joy_enable` | 1 | 0: the sticks do nothing |
| `joy_lookspeed` | 260 | degrees a second, stick fully over |
| `joy_pitchscale` | 0.7 | vertical speed as a share of horizontal |
| `joy_response_look` | 2 | curve: 1 linear, higher = finer near the centre |
| `joy_lookaccel` | 1 | held at the edge, turning ramps up to (1 + this) times |
| `joy_invert` | 0 | invert vertical look |
| `joy_deadzone_move` / `joy_deadzone_look` | 0.15 / 0.12 | stick deadzones |
| `joy_sprintToggle` | 1 | the stick click sprints until you stop |
| `joy_vibration` | 0.6 | rumble on firing and on being hit; 0 = off |

## Aim assist

Controller only — a mouse never gets it.

- **Slowdown** (`joy_aimassist_slowdown`, 0.4): with the crosshair on or near
  a target the look stick turns slower, so a small correction stops on it.
- **Tracking** (`joy_aimassist_strength`, 0.5): while you are steering (either
  stick in use) the view follows that share of a target's movement across it,
  including the drift your own strafing causes. Thumbs off the sticks, it does
  nothing.
- **Snap** (`joy_aimassist_snap`, off): pressing aim with a target close to
  the crosshair turns onto it.

Targets are players who are alive, in sight and not on your team, training
dummies, and anything tagged `AimAssistTarget` (tag a pack's bots with it).
The help reaches about 4.5 studs either side of the chest, out to
`sv_aimassist_range` (300) studs.

`joy_aimassist 0` turns it off for yourself; `sv_aimassist 0` turns it off for
the whole server.
