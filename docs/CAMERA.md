# The camera: scroll to zoom

The camera's zoom is the engine's, for **any mode** that turns it on:
`sv_camera_zoom 1` (a mode's `Glacier.Set("sv_camera_zoom", true)` while it runs).
Tycoon does; Multiplayer and Zombies leave it off, so the wheel changes weapon there as it did.

- **The wheel** goes out and in, further a notch the further out you are, and quicker the
  quicker you spin it. It glides rather than steps, the view opens a little as it
  flies out, and close in it is over your shoulder; further out it comes behind you
  and rises, for a look at the whole plot. A wall in the way brings it in, as in third
  person always.
- **All the way in** is first person, gun in hand. One notch out is third.
- **Aiming a gun** (sights or scope) is from your eye, then back out to where you were.
- **Weapons** are on their number keys and Q while the wheel zooms. A wheel bound to
  something else (jump, say) stays bound to that.
- **On a controller** press the right stick in (R3): out to 20 studs, in to 10, into your
  eyes, as Roblox's own camera does. It takes the quick melee's place while the zoom is on. The third-person button steps out: close, middle, far, then your
  own eyes. **On a phone**, pinch on the right of the screen, or **VIEW**.
- **Keys:** `bind equal zoomin`, `bind minus zoomout`.

## Round your avatar

Scrolled out, the camera is loose, as Roblox's own is: hold the **right mouse button** to
turn it about you. The cursor is on the screen otherwise. You walk by where the camera looks;
stand still and you keep facing where you were.

- **Your body faces the way you are really going**, not the way you press: it goes with a glide
  over ice, round the curve of a hop, along a ramp, and turns about before a skid is over. Setting
  off, or pushing at a wall, it is the way you press; on a conveyor too, whose speed is not yours.
  How you move is the same with it on or off (a dive from standing still goes the way you face). `avi_facevelocity 0` (Settings: *Face the way you
  move*) is the way you press, always.

- **What you do goes to the cursor.** A gun shoots at what is under it. A pick or a knife goes to what is under it if that is near (16 studs), else
  straight ahead of you. **E** takes what is in front of you, or what the cursor is on.
- **You stay facing your own way** as you do it. `cl_camera_turn 1` (Settings: *Turn to the mouse*)
  has you turn to the cursor as you shoot or swing.
- **Ctrl** locks the camera behind your shoulder, and lets it go again, like Roblox's shift
  lock: the mouse looks, and you face where it does. It stays as you left it when you scroll in
  and out. In your own eyes there is nothing to lock, and Ctrl dives as it does everywhere;
  scrolled out, hold C while sprinting to dive.
- **The right mouse button** turns the view here, so aiming down sights is for when the
  camera is locked or you are in your own eyes.
- **A controller and a phone** turn the camera about you with the stick or a finger. There is no
  button for the lock until you give it one: `bind <button> camlock`, or Settings > Keys, *Lock the
  camera (zoomed out)*.
- `sv_camera_zoom_free 0` (a mode's) or `cl_camera_free 0` (yours) keeps it behind you always.
- A pack that aims something itself asks `Glacier.Look()`: the way what you do goes, whatever
  the camera is doing.

| Cvar | Default | |
|---|---|---|
| `sv_camera_zoom` | 0 | on, for everyone |
| `sv_camera_zoom_max` | 45 | studs, the furthest (Tycoon: 60) |
| `sv_camera_zoom_free` | 1 | scrolled out it goes round you; 0: always behind you |
| `cl_camera_free` | 1 | the same, yours (Settings: Free camera zoomed out) |
| `avi_facevelocity` | 1 | your body is turned the way you are moving; 0: the way you press (Settings: Face the way you move) |
| `cl_camera_turn` | 0 | 1: you turn to the mouse as you shoot or swing (Settings: Turn to the mouse) |
| `cl_camera_zoom_wheel` | 1 | 0: your wheel goes on changing weapon (Settings: Scroll to zoom) |
| `cl_camera_zoom_stick` | 1 | 0: R3 goes on being the quick melee (Settings: Right stick press zooms) |
| `cl_camera_zoom_speed` | 1 | how far a notch goes |
| `cl_camera_zoom_rush` | 1 | the view opening and closing as it flies |
