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
| B | crouch (**hold**: prone; **sprinting, hold**: dive); C on a keyboard is the same | |
| X | **tap** reload (nothing to reload: inspect), **hold** use (pick up, open, buy) | get out |
| Y | next weapon (round your guns) | get out |
| RB | throw a grenade (hold to cook) | |
| LB | hotbar wheel (hold, right stick picks) | |
| L3 | sprint (click; lasts until you stop) | |
| R3 | quick melee (`+melee`); where a mode has scroll to zoom on, the camera's zoom | |
| D-pad up / down / right / left | scores / drop / third person / torch (Multiplayer: left is your classes; Zombies has its own, below). The instrument bottom right shows them | |
| View (Back) | menu | |

**Where a mode has scroll to zoom on** (Tycoon; `sv_camera_zoom`), pressing the right
stick in (R3) goes round Roblox's own zoom levels, in Roblox's own order: from your eyes
out to 20 studs, in to 10, and back into your eyes. It is there in place of the quick melee, unless you
put something of your own on R3, or bound `zoomlevel` to another button, or turned it off
(`cl_camera_zoom_stick 0`; Settings: Right stick press zooms). The third-person
button steps the camera out: close, middle, far, then back into your own eyes
([TYCOON.md](TYCOON.md#scroll-to-zoom)). Zoomed out, the right stick takes the camera round
you; `bind <button> camlock` puts its lock on one of your buttons.

**X does two things.** A tap reloads; held on something you can use (a
weapon on the floor, a door, a wall buy) it uses it once the bar under the
prompt fills. With nothing to use in front of you it reloads the moment it
goes down. A profile saved before this (X reload, Y use) is moved over.

**Inspect is on the reload button** (R on a keyboard) when there is nothing to
reload: a full magazine, no rounds left to put in it, or something that takes
none. It no longer has F and d-pad left: F is free, d-pad left is the torch, and a
profile that still had it there is moved over. For a key of its own, bind Inspect in Controls
(`bind f +lookatweapon`).

Start stays with Roblox, which keeps it for its own menu.

**A held button that doesn't reach its bind** (some pads' stick presses
don't always arrive through Roblox's input actions) is pressed from the
raw input instead, a moment later, and let go with the button. If one
still does nothing, `input_watch` shows whether the press reaches the
game at all, and `input_why r3` what it's bound to.

## The d-pad in Zombies

While Zombies runs the d-pad is Black Ops 3's:

| D-pad | Key | |
| --- | --- | --- |
| Up | Z | burns the card in your hand (docs/CARDS.md) |
| Down | 4 | your shield up, or back to your gun |
| Right | B | a trip mine at your feet, or a special gun's other way of firing |
| Left | N | the quest item you carry, put where it goes |

It lies over the layout above, not in place of it: a button you gave something
of your own keeps that, and one of these four put on another button stays
there. A pack does the same, with the instrument in the corner to match:
`Glacier.DPad` ([PACKS.md](PACKS.md#the-d-pad-your-way)). Tycoon's are left: home,
down: put down what you carry, right: the store.

## Changing them

The buttons are ordinary binds. Rebind them in **Options → Controls** (press
the row, then the button) or in the console: `bind buttony +use`
(`+usereload` is X's tap-reload, hold-use). Names are
Roblox's (`buttona`, `buttonr2`, `dpadup`), and the console also takes the
printed ones: `rt`, `lt`, `rb`, `lb`, `l3`, `r3`, `start`, `select`.
A profile saved before controllers were supported gets this layout on every
button it has not used.

## Prompts follow your hands

Every on-screen key prompt shows the key for whatever you touched last: "Hold E
to pick up AK-47" after the keyboard, and after the pad the same with **a picture
of its button** where the E was, as the keys are bound now, not as they shipped.
Use and reload prompts, the menus' hints, the lobby, the class and respawn prompts,
the spectator bar, the card pop-up, Settings (its hints and the Keys page), the
hotbar wheel, the mod menu, the loading screen and Entropy Station all do. The
pictures are a PlayStation 5 pad's or an Xbox one's, by the connected controller;
`joy_glyphs` (Options → Controller → Button names) forces one if the guess is wrong.

They are one picture to upload: `assets/hud/buttons.png` (drawn by
`tools/art/buttons.py`), its id in `GlacierModules/ButtonIcons`, `SHEET`. At 0 the
buttons are written by name: "Hold Square to pick up AK-47".

Spectating on a pad: A changes mode, RB / LB switch player, the right stick
looks; in the free camera the left stick flies, RT / LT rise and sink, and
d-pad up / down change speed.

The Entropy Station backpack opens on d-pad up on a pad (taking it from the
scoreboard unless you have moved that). In the box view X takes all, Y
stores matching and B closes; moving single items still needs a mouse.

A prompt of your own, in any pack or mode, in any label with one line in it:

```lua
local ButtonIcons = require(ReplicatedStorage.GlacierModules.ButtonIcons)
ButtonIcons.Write(label, "Hold " .. (Glacier.Input.KeyMark("+use") or "Use") .. " to open")
ButtonIcons.Write(label, ButtonIcons.Mark("buttona") .. "  ready")   -- a button, not a command
```

`KeyMark` is the button on a pad and the key's name on a keyboard; `Write` takes the
label's own font, size, colour, alignment and fading. (`Input.KeyLabel(command)` is
the name in plain letters, for anything that is not a label.) Listen to
`Input.DeviceChanged` if it is not redrawn every frame. A pack
command can ship a pad button too: `Input.DefineCommand(name, def, "i", "dpadup")`.
One that is held rather than pressed has `onPress` and `onRelease` in its `def`.

In menus the first button is selected when the menu opens; the d-pad moves,
A presses, B backs out of Settings (or out of a search first), LB / RB change
page, and left / right on the d-pad move a slider or step a choice. Moving
onto a page's tab opens it, and the line under the page describes whatever
is selected -- there are no hover tooltips a controller cannot open.

## Settings (Settings → Controller)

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

## One press does one thing

Every menu listens for buttons by itself, and so does the game, so a press is taken by
whoever acts on it (`GlacierModules/Press`). B that closes the settings does not also go
back in the menu under them, nor crouch once the last menu is gone; the A that opens a menu
does not press its first button on the way up; a push of the stick that leaves a page is not
a push in the one behind it. The same goes for the keyboard. In a menu of your own:

```lua
local Press = require(ReplicatedStorage.GlacierModules.Press)
UserInputService.InputBegan:Connect(function(input)
	if not open or input.KeyCode ~= Enum.KeyCode.ButtonB then return end
	if not Press.Take(input) then return end   -- somebody has had this press already
	close()
end)
```

A menu that moves its own cursor (rather than Roblox's selection) calls `Press.Own()` every
frame it is on top, and nothing is selected under it. `MenuScreen` does all of this for you.

## The settings panel on a pad

It goes row by row: up and down move to the setting above or below, in a
straight line, whatever kind of control it is. Left and right (d-pad or
left stick, held to keep going) change the selected setting: a switch on
or off, a slider a notch, the next choice. A bright ring shows what is
selected, the row is lit orange, and what it does is under the page.

| Button | Does |
| --- | --- |
| up / down | the setting above / below |
| left / right | change it (held: keeps going) |
| A | press it; on a page's tab, go into the page |
| X | put the selected setting back to its default |
| Y | search |
| LB / RB | the page before / after |
| LT / RT | six settings up / down |
| B | back up to the tabs, then close |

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
