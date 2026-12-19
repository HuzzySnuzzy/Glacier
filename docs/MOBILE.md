# Phones and tablets

On a touch screen the engine draws its own controls (Player/Touch), fitted
to the screen's safe area: clear of a notch or Dynamic Island, the rounded
corners, the home bar and Roblox's own buttons. They are laid out from the
screen's short side, so a wide phone like an iPhone Pro Max (about 956 x
440 points in landscape) gets the same layout, to scale, as a tablet.
Whichever you used last — touch, keyboard and mouse, or a controller — is
in charge, so a phone with a controller connected plays as a controller,
and putting a finger back on the screen brings the touch controls back.

## The controls

| Where | What | Does |
| --- | --- | --- |
| Left thumb | the stick | appears where your thumb goes down on the left; how far you push is how fast you go. Push it on past its ring, forwards, to sprint until you stop (the arrow above it lights). In a car: steer and the pedals |
| Right thumb | drag anywhere not a button | look. Through a scope a drag turns as far on screen as it would unzoomed |
| Bottom right | **FIRE** (big) | fire (`+attack`). Drag from it to look while you fire |
| | **AIM** | a tap in, a tap out (`+attack2`: sights or scope) |
| | **CROUCH** | tap to crouch or stand; hold a moment to go prone (sprinting: dive) |
| | **JUMP**, **RELOAD**, **NADE**, **MELEE** | jump; reload (with a gun out); throw a grenade (hold to cook); quick melee |
| | **SWAP** | the next weapon (out of the sights first) |
| | **USE** | comes up when there is something to use: hold it (pick up, open, buy, revive) |
| Left | **FIRE** | a second trigger over the stick, to shoot with one thumb and look with the other (Settings > Touch) |
| Top middle | **MENU**, **SCORES**, **CHAT**, **LIGHT**, **VIEW** | the menu; the scoreboard (a tap shows it, a tap hides it); chat (the phone's keyboard comes up); the flashlight; third person |
| Bottom middle | the hotbar | tap a slot to take it up |
| Driving | **BRAKE**, **EXIT** | handbrake; get out |

Prompts name the button: `[Hold USE] Pick up AK-47`. The aim assist works
for touch as it does for a controller (`cl_touch_aimassist`, and the
server's `sv_aimassist`). The controls go away under any menu, while dead
and in a cutscene.

## The screen on a phone

With the touch controls up, the engine's health goes to the top-left and
the gun and its ammo to the top-right, below Roblox's own buttons, out from
under your thumbs; the hotbar narrows to fit between them; chat moves up
over the stick. The HUD, chat, the spectator line, the main menu and the
Zombies lobby keep inside the safe area on any phone. Settings and other
full-screen menus are drawn a third bigger on a phone than a straight fit
would make them, so they can be read and tapped; their lists scroll.

## Settings (Settings > Touch)

| Cvar | Default | |
| --- | --- | --- |
| `cl_touch` | 1 | 0 never, 1 on a touch screen while you play by touch, 2 always (to try them with a mouse) |
| `cl_touch_sens` | 0.3 | degrees the view turns per point you drag |
| `cl_touch_scale` | 1 | the buttons' size (0.6 to 1.5) |
| `cl_touch_opacity` | 0.6 | how solid they are drawn |
| `cl_touch_aimassist` | 1 | aim assist for touch |
| `cl_touch_autosprint` | 1 | push the stick on past its ring to sprint |
| `cl_touch_leftfire` | 1 | the second fire button on the left |
| `cl_touch_lefty` | 0 | mirrored: the stick on the right, the buttons on the left |

To try the controls in Studio, use the device emulator (Test > Device, a
phone in landscape), or set `cl_touch 2` and drag with the mouse.

## For packs

- **A button for a command:** `Input.DefineCommand(cmd, { label = "Backpack", touch = "BAG" }, key)`
  puts a **BAG** button on the top row that runs it (Entropy Station's
  backpack does this). A modal panel it opens needs its own close button:
  there is no key to press on a phone.
- **Your HUD:** while the touch controls are up the local player's
  `GlacierTouch` attribute is true. Move what sits in the bottom corners
  (`plr:GetAttributeChangedSignal("GlacierTouch")`), and set your ScreenGui's
  `ScreenInsets` to `DeviceSafeInsets`. Zombies moves its round and perks
  top-left (smaller) and its points top-right, under the ammo.
- **Your prompts:** `Input.KeyLabel(command)` gives the button's name on a
  touch screen ("USE", "AIM"), the key's elsewhere.
