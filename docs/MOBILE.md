# Phones and tablets

On a touch screen the engine draws its own controls (Player/Touch), fitted
to the screen's safe area: clear of a notch or Dynamic Island, the rounded
corners, the home bar and Roblox's own buttons. They are laid out from the
screen's short side, so a wide phone like an iPhone Pro Max (about 956 x
440 points in landscape) gets the same layout, to scale, as a tablet.
Whichever you used last — touch, keyboard and mouse, or a controller — is
in charge, so a phone with a controller connected plays as a controller,
and putting a finger back on the screen brings the touch controls back.
On a phone it takes a real key, button or stick to leave the touch layout:
the made-up mouse events a finger also sends don't count, so it never
flips while you play, and it stays while you are dead or in a menu.

## The controls

| Where | What | Does |
| --- | --- | --- |
| Left thumb | the stick | appears where your thumb goes down on the left; how far you push is how fast you go. Push it on past its ring, forwards, to sprint until you stop (the arrow above it lights). In a car: steer and the pedals |
| Right thumb | drag anywhere not a button | look. Through a scope a drag turns as far on screen as it would unzoomed |
| Bottom right | **FIRE** (big) | fire (`+attack`). Drag from it to look while you fire |
| | **AIM** | a tap in, a tap out (`+attack2`: sights or scope) |
| | **CROUCH** | tap to crouch or stand; hold a moment to go prone (sprinting: dive) |
| | **JUMP**, **RELOAD**, **NADE**, **MELEE** | jump; reload (with a gun out); throw a grenade (hold to cook); quick melee |
| | **USE** | comes up when there is something to use: hold it (pick up, open, buy, revive) |
| Left | **FIRE** | a second trigger over the stick, to shoot with one thumb and look with the other (Settings > Touch) |
| Top right | **MENU**, **SCORES**, **CHAT**, **LIGHT**, **VIEW** | the menu; the scoreboard (a tap shows it, a tap hides it); chat (the phone's keyboard comes up); the flashlight; third person |
| Bottom middle | the guns you have | tap one to take it up (out of the sights first) |
| Top right | the dial | its four keys are buttons, the same as a controller's d-pad: in Zombies your card, mines, shield and quest item; elsewhere what the dial shows there |
| Driving | **BRAKE**, **EXIT** | handbrake; get out |

Where a mode has scroll to zoom on (Tycoon; `sv_camera_zoom`), **pinch** on the right
of the screen to zoom the camera ([TYCOON.md](TYCOON.md#scroll-to-zoom)). Zoomed out, a drag
takes it round you.

Prompts name the button: `[Hold USE] Pick up AK-47`. The aim assist works
for touch as it does for a controller (`cl_touch_aimassist`, and the
server's `sv_aimassist`). The controls go away under any menu, while dead
and in a cutscene.

## The screen on a phone

One plan says where everything goes (GlacierModules/TouchHud), for the
engine, Multiplayer and Zombies alike, so nothing lies on anything else:

- **Top left**, under Roblox's buttons: the minimap, and beside it health
  and what the mode shows (the score and who killed whom; the round and
  perks). Chat is under it, the newest lines only.
- **Top right**: the dial with your ammo, clear of FIRE and AIM. In Zombies
  your points are beside it.
- **The middle** stays free for the fight: big news at the top, and under the
  crosshair what USE does here.
- **Bottom middle**: the guns you have, no empty slots.

The scoreboard is not kept in the corner on a phone: **SCORES** brings up the
big one, and the buttons round FIRE make room for it. The HUD, chat, the
spectator line, the main menu and the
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
- **Your HUD:** ask `Glacier.TouchHud` (client) where things go. `Now()` is
  the plan for this screen, or nil when you don't play by touch (lay it out
  as on a desk); `Connect(fn)` calls you when that changes. The places are
  listed at the top of the module: a mode's own things go in `own`, `second`
  and `third` beside the map, `points` and `beside` at the dial, `banner`,
  `news`, `low` and `timers` in the middle. Set your ScreenGui's
  `ScreenInsets` to `DeviceSafeInsets`.

  ```lua
  local function layout()
      local plan = Glacier.TouchHud.Now()
      if plan then
          Glacier.TouchHud.Put(scoreFrame, scoreScale, plan.own)   -- scoreScale: its UIScale
      else
          scoreScale.Scale, scoreFrame.Position = 1, UDim2.new(1, -20, 0, 20)
      end
  end
  Glacier.TouchHud.Connect(layout)
  layout()
  ```

- **Moving something for everyone:** change its place in `TouchHud.Plan`, then
  run `lua5.1 tools/test_touchhud.lua .`: it lays the plan out on every phone
  and tablet it knows and names whatever overlaps.
- **Your own dial's keys:** `TouchHud.Dial(key, fn)` says where the ring is,
  and its four keys can be tapped.
- **Your prompts:** `Input.KeyLabel(command)` gives the button's name on a
  touch screen ("USE", "AIM"), the key's elsewhere.
