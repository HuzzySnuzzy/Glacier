# Attachments and camos

Guns take **attachments** (optics, magazines, grips, stocks, lasers and
lights, keychains) and **camos** (a picture or a colour over the gun, still
or moving). The shared code is `ReplicatedStorage.GlacierModules.Gunsmith`. The server half
is `Glacier1/GunsmithServer`; on the client, `Player/GunsmithMenu` is the
menu and `Player/WeaponGear` draws lasers and keychains, `Player/CamoMotion` moves
camos.

## Using them

- **N opens the gunsmith** (`gunsmith`; Escape, Backspace or B closes it).
  It shows the gun in your hands:
  - **Left:** the slots something goes on, on this gun, plus Camo, each with
    what's on it now.
  - **Middle:** the gun as it would be. Drag it to turn it.
  - **Right:** what goes in the chosen slot.
  - **Bottom:** what that does to the gun's numbers.

  Picking one puts it on at once. The gun is swapped in your hands and keeps
  its rounds, up to what its magazine holds now.
- **The console:**
  - `attachments` lists what goes on the gun in your hands, and the camos.
  - `attach RedDot` puts one on.
  - `attach none optic` takes one off (`attach none` takes them all off).
  - `camo HexGrid` and `camo none`.
- **A gun light** shines on the flashlight key (middle mouse) from the gun
  instead of your chest.
- **A laser** is always on while whoever holds it is alive and in sight.

| Setting | Default | |
|---|---|---|
| `sv_gunsmith` | true | the gunsmith opens on the gun in your hands (N). Off: it doesn't, the `camo` command is refused, and only a game mode changes a gun; presets still open (Zombies turns it off) |
| `sv_attachments` | true | players change attachments. Off: only a game mode does (Zombies turns it off) |
| `sv_camos` | true | players change camos. Off: only a game mode does |
| `cl_lasers_others` | true | other players' and NPCs' lasers are drawn |
| `cl_camo_motion` | 2 | moving camos: 0 all still, 1 only your own gun's, 2 everyone's (Settings, Graphics: Moving camos) |
| `cl_camo_rate` | 30 | times a second a moving camo moves on (Camo motion rate); a camo nobody within 120 studs has in view isn't drawn |

## How it works

A gun with attachments or a camo is **a gun of its own**, a derived weapon
(`ItemRegistry.Derive`) named `<gun>@<attachments>#<camo>`, for example
`ak47@RedDot+ExtendedMag#HexGrid`. It's made the first time anyone asks for
it: its model first (the gun's, with the attachments placed and the camo on,
at the ReplicatedStorage root), then its module. Because of that, everything
else already works with it: damage, recoil, ammo, the viewmodel, everyone's
view of you, NPCs, drops and pickups (a dropped gun keeps its attachments).

Its stats carry `attached` (`{ optic = "RedDot", ... }`), `attachBase` (the
gun before them) and `camo`. `ItemRegistry.BaseOf(class)` goes back to the
gun it all started as. A wall buy uses that to sell ammo to its gun however
it has been changed.

## Which guns an attachment goes on

**An attachment goes only on the guns it has been given a place on.** A gun
can have the Red Dot when its model has a point named after the slot and the
attachment, `Optic_RedDot`: that is both the leave to put it on and the place
it sits. No other gun is offered it, and the server refuses it there. So a
drum magazine goes on the rifles you put it on and never on a sniper.

Dev Tools' **Gunsmith** tab does it (below): pick the attachment, pick a gun,
**Put it on** or **Place it by hand**. The point is on the gun's model, so a
copy of the gun (an upgraded one) has it too. Its name is the attachment's
module: rename the module, or change its slot, and it has to be put on its
guns again.

What a player had saved on a gun it doesn't go on (a class, a preset) is left
off that gun. A slot nothing goes on isn't listed for it in the menus.

**The gun's own points.** Each slot also has an **Attachment on the gun's
model** with the slot's name: where an attachment starts when it is put on.
By themselves they let nothing on:

| Slot | Point | |
|---|---|---|
| optic | `Optic` | on top, where a sight sits. It is also the way the gun faces when it is aimed by an optic |
| mag | `Mag` | or, with none, the gun's own magazine (found the way the mag drop finds it). The attachment takes its place, the gun's own is hidden, and a dropped mag is the new one |
| grip | `Grip` | under the front |
| stock | `Stock` | at the back |
| rail | `Rail` | where a laser or light clamps on |
| charm | `Charm` | where a keychain hangs from |

Each point is turned the way the gun is: **-Z (its LookVector) points down
the barrel** and **+Y is the gun's up**, whatever the slot (a grip's point,
under the gun, still has +Y up). Dev Tools places the points (below) and can
guess them from the gun's shape.

**Keychains** have no model and no place of their own: every gun with a
`Charm` point takes any of them, unless the keychain's `fits` names its guns.

The weapon's module can still say no to what was put on it:

```lua
attachments = false,                                -- none at all
attachments = { optic = false, mag = { "AK_Drum" } }, -- no optic; only that mag
```

A game mode can put anything on a gun all the same (`Glacier.GunWith`): with
no place for it there, it goes on the gun's own point.

## Making an attachment

A ModuleScript in a pack's **Attachments** folder (it goes to
`ReplicatedStorage.GlacierContent.Attachments`), with **its model inside it** (or next to
it, with its name):

```lua
return {
    name = "Red Dot",
    slot = "optic",           -- optic | mag | grip | stock | rail | charm
    desc = "A dot to aim by", -- said in the gunsmith
    stats = {
        scale = { ["recoil.scale"] = 0.85 },   -- times
        add   = { magSize = 10 },              -- plus
        set   = { reloadTime = 1.8 },          -- instead
    },
    hides = { "RearSight" },  -- the gun's own parts it hides
    -- optic: zoom = 50 (the aimed field of view), adsTime = 0.3,
    --        eyeRelief = 1.1 (studs from the eye, aimed),
    --        scope = { ... } (a whole scope: a weapon's `scope`, picture and all)
    -- rail:  laser = { color = { 255, 40, 40 }, range = 250, width = 0.035, dot = 0.12 }
    --        flashlight = { range = 75, angle = 26, brightness = 2.8, color = { 255, 244, 228 } }
    -- charm: image = "rbxassetid://...", back = "rbxassetid://...", size = 0.3, chain = 0.4, links = 4,
    --        fits = { "ak47", "ar" } (only these guns, or ammo types)
}
```

Stats use the same paths as the weapon lab (`accuracy.moving`, `ads.zoom`).
A gun without a number is not given one by `scale`.

**Its model:**

- A `Mount` Attachment where it meets the gun, turned the same way as the
  gun's point. It goes on its place on the gun.
- **An optic:** an `AimPoint` Attachment on its sight line. Aimed, the gun is
  lined up by it and not by the gun's Aim animation, which knows nothing of
  the optic: turned by the gun's own axes (its `Optic` point), so it sits
  level with the barrel straight ahead, and the sight brought to `eyeRelief`
  studs in front of the eye (1.1 if it has none).
- **A laser or light:** an `Emitter` Attachment, pointing the way it shines.
- **A keychain:** no model. Its picture goes on a card that hangs on a little
  chain and swings as the gun moves.
- Glass is left bare under a camo by itself (below, Which parts take a camo).

## In Dev Tools

**Weapons tab, 4. Attachment points** (for any gun, under the muzzle
section):

- **Guess all** puts every slot's point by the gun's shape: the optic on top,
  the grip and the rail under the front, the stock at the back, the keychain
  on the right by the grip, the mag on the gun's own magazine. Each slot also
  has its own Guess and Remove.
- **Place by hand** shows each point as a coloured marker on a copy of the gun:
  pick one, move and turn it with Studio's tools, **Save** writes them back
  into the gun's model.
- Per slot, of what was put on the gun: **Any**, **None**, or only some (type
  their names, with commas), written to the module's `attachments`.
- Under a slot, the attachments that go on this gun, each with **Take it
  off**. They stay where they were put when the slot's own point moves.

**The Gunsmith tab** lists every attachment and camo (each pack's, this
place's own, and the engine's camos):

- **An attachment:** its name, slot, what it says, the parts it
  hides; what it does to the numbers, a row each: times, plus or instead,
  picked from a drop-down list of every weapon number with what it means
  (type to narrow it, or Enter a path of your own); an optic's aimed view, aim time and full scope; a laser and a light
  with their colours and sizes; a keychain's picture, back, card size, chain
  and links. **Use selected** makes the selected Model its model.
- **Guns it goes on:** every gun, the ones that can have it marked ✓. Pick
  one: the preview shows it there (one that can't have it yet, where it would
  sit), and then
  - **Put it on** lets that gun have it, sitting on the gun's own point for
    the slot (guessed from its shape if it has none);
  - **Place it by hand** (**Move it by hand** once it is on) puts the gun and
    it in a black room far above the map. Move and turn it with Studio's Move
    and Rotate until it sits right. **Save on** that gun lets it have it,
    right there; no other gun changes. Once it is on several, **Save, and
    move it the same on the others** moves it by as much on all of them;
  - **Take it off:** that gun can't have it any more.

  An optic's **AimPoint** (the sight line) and a rail's **Emitter** are
  markers to move in the room too, the same on every gun, and so is the gun's
  own point. Each save is one Ctrl+Z. If the gun's module refuses it
  (`attachments`), it says so here.
- **Guess points** puts its Mount, AimPoint and Emitter by its shape. On the
  guns it goes on it stays where it is.
- **A camo:** its picture, tile, tint, see-through, the gun's colour and
  material under it, meshes' own texture or tiled, and how it moves (scroll,
  frames, rainbow, pulse).
- **The preview** (bottom right of the 3D view) puts it on any gun you pick,
  placed as the game places it; a laser draws its beam, a keychain hangs its
  card, a moving camo moves.
- **Save** writes the module (one Ctrl+Z). **New** makes one in a pack (or
  this place), an attachment with a box to replace.

## Making a camo

A ModuleScript in a pack's **Camos** folder (it goes to
`ReplicatedStorage.GlacierContent.Camos`):

```lua
return {
    name = "Tiger",
    texture = "rbxassetid://...", tile = 2,     -- a tiled picture; studs a tile
    color = { 255, 255, 255 }, transparency = 0, -- its tint
    partColor = { 40, 40, 40 },                 -- the gun under it, recoloured
    material = "Metal",
    meshTexture = false,  -- on a mesh, tiled onto each side instead of by its UVs (the default)
    -- MOVING (any of these): the same on every screen
    scroll = { 0.5, 0 },                         -- studs a second, across and down
    frames = { "rbxassetid://...", "rbxassetid://..." }, fps = 12,   -- a flipbook
    hue = 0.1,                                   -- round the rainbow, turns a second
    pulse = { speed = 1, min = 0, max = 0.6 },   -- the picture fading toward the gun's own colour and back
    fxColor = { 105, 25, 210 },  -- the gun's muzzle flash and tracers in this colour
    price = 2500,   -- FOR SALE: bought with credits, for every gun (docs/CAREER.md); without one a gun's level unlocks it, for that gun
    hidden = true,  -- never in the gunsmith: only a game mode or the mod menu puts it on
    reflectance = 0.14,  -- how much the gun under it mirrors
    glow = 2,            -- it lights up by itself, brighter where it is whiter (2: fully)
    glowColor = { 255, 130, 35 },  -- in this colour (its `color`, or `fxColor`, if left out)
    drawn = { kind = "magma", seed = 5, speed = 1 },  -- a pattern the game paints itself (below)
    streaks = { seed = 23 },  -- glowing cracks the game draws itself (below)
    colors = {  -- the same camo in several colours (anything in one is over the camo's own)
        { name = "Red", color = { 255, 42, 36 } }, { name = "Blue", color = { 48, 130, 255 } },
    },
}
```

**In several colours** (`colors`): each is a camo by itself, `Obsidian_Red`,
`Obsidian_Blue`..., with its flash and tracers in its colour unless it says
another `fxColor`. `Gunsmith.RollCamo("Obsidian")` gives the name of one at
random; given one's own name, that one.

**Painted by the game** (`drawn`): a pattern it paints itself from `seed`
(`GlacierModules.CamoArt`), so nothing has to be uploaded to see it.
`colors = { { r, g, b }, ... }` in it are its colours, if not its own.

| `kind` | | its colours |
|---|---|---|
| `blobs` | patches of paint (Woodland) | the ground, then each patch over it |
| `shards` | splinters of ice (Arctic) | light to dark, the first the most |
| `stripes` | a tiger's | coat, lighter coat, stripes |
| `pixels` | blocks (Digital) | light to dark |
| `weave` | carbon fibre | dark, light |
| `folds` | folded steel (Damascus) | dark, light |
| `filigree` | engraved scrolls, the gun's colour between (Gold) | the cut, its shining edge |
| `hex` * | cells lit by waves going through them | white: the camo's `color` |
| `facets` * | cut glass going round the rainbow (Prism) | |
| `magma` * | glowing cracks in rock | |
| `stars` * | a nebula and stars (Galaxy) | the dark, then three lights |
| `caustics` * | light through water (Tide) | deep, shallow, light |
| `code` * | signs falling in columns (Code Rain) | white: the camo's `color` |
| `glitter` * | foil with flakes flashing and sparks flaring over it (Pink Glitter) | the dark, the foil, the sparks |

Those with a * move with `speed` (1 as made, 2 twice as fast; without it
they stay still). `weave` and `filigree` are the same from any seed.

**Uploading one.** `assets/camos` has each camo's pattern as a picture,
four times as fine. As its `texture` a still camo wears it from then on; a
moving one wears it, still, where live pictures aren't allowed. After changing a pattern: `python3 tools/make_camo_textures.py
Magma` (its module's name; none: all of them) paints it again, to upload
again.

**Streaks** (`streaks`): cracks with light running along them over faintly
shining glass, drawn by the game from `seed` (`GlacierModules.CamoStreaks`;
another number, other cracks): nothing has to be uploaded to see them. All of
a camo's colours share the one picture (256 x 256), tinted. Upload the still
one as its `texture` as well: it is what shows where live pictures aren't
allowed (Zombies' Obsidian's: `assets/camos/obsidian.png`).

**Glowing in the dark** (`glow`). For streaks, `hex`, `magma`, `stars` and
`code`, `Player/CamoMotion` makes the gun's parts Neon in the glow's colour,
and paints the camo the other way round: solid where it is dark, see-through
where it glows. So the light is the gun's own, and no darkness hides it. A
moment after a gun is drawn, once its camo is on every side, it lights up.
Three things don't glow this way, and only ask Roblox to (`EmissiveMask`, which
it may not do for a Texture yet): a camo that is an uploaded picture, a part
shaped by a SpecialMesh, and any camo where live pictures aren't allowed.

**A hidden camo** (`hidden = true`, the **Hidden** switch in Dev Tools)
is a special one: the gunsmith never lists it, it can't be chosen in hand,
by the `camo` command or as a preset, and `attachments` leaves it out of
its list. A gun only gets it when a game mode puts it on (Zombies'
Obsidian camo, on every upgraded gun) or from the mod menu (Weapons >
Camos). A gun that has one keeps it: its camo can't be changed in the
gunsmith (attachments still can), and a preset's camo doesn't replace it.

**On a plain part** the picture goes on every side as a tiled Texture.

**What moving costs.** Setting anything on a Texture (its offset, its tint,
how see-through it is) appears to have Roblox build again the gun it is on,
and the arms that hold it: the finer the mesh, the longer the hitch. So
nothing is set on a gun to move its camo. Each moving camo is one **live
picture** (an EditableImage, 128 x 128, `Player/LivePictures`), put once on
every gun in it, and only the picture is drawn again, `cl_camo_rate` times a
second (`Player/CamoMotion`). A gun's triangles don't come into it. Roblox
shows a change to one live picture a frame, so they take turns, the gun in
your hands having every other one. A camo that only turns the gun's own
colour (`hue`, no picture) sets the parts' Color, which is cheap. One the
game paints is 256 x 256 (water 128), only what changed in it painted again,
20 or 30 times a second; a still one is painted once.

**A gun is never given a used picture.** Roblox has a fault where a live
picture that has come off something can stay blank for good wherever it is put
next, which on a camo that glows leaves a bare shape of light. So guns share a
camo's picture only until one of them is put away; after that the next gun
drawn gets a new one, and the old one is let go when nothing wears it (at most
six of a camo at once, besides your own; `camo_info` says how many).

**Live pictures have to be allowed.** In Studio they work as they are. A
published game needs **Allow Mesh / Image APIs** on (Studio: Experience
Settings, Security; Roblox may have its owner verify their age and ID first).
The camo's picture has to be owned by the game's owner or shared with them.
Without that a camo with a picture stays still, as it starts; `camo_info` in
the console says which camos move and what is wrong with the others. Beads of
rain gather the same way.

**On a mesh** (a MeshPart, or a Part with a SpecialMesh) the camo takes the
place of the mesh's own look: its SurfaceAppearance and its texture, which
would otherwise hide the camo's colour and material, are taken off. Its
picture goes on by the mesh's own UVs, as its texture, and a flipbook swaps
its frames there. It is tiled onto each side instead when the camo scrolls,
pulses, or goes round the rainbow on a MeshPart (only a tiled picture can),
or with `meshTexture = false`. A SpecialMesh takes the camo's tint; a
MeshPart's own texture can't be tinted.

### Which parts take a camo

Every part of the gun and its attachments takes the camo, except:

- **glass**: a part of Glass, ForceField or Neon, one that is see-through,
  or one named with glass, lens or reticle (a scope's lens, a red dot's
  reticle, a glowing dot);
- **a part tagged `camo_ignored`** (a Roblox tag; on a model, everything in
  it).

The nearest say wins, from the part up through the models it is in. The
`NoCamo` attribute says it too: `true` leaves it bare, and `false` makes it
take the camo even when it looks like glass or a model it is in is tagged.

**In Dev Tools** (Gunsmith tab), **Which parts take a camo** lists every
part of the gun under Preview on (on a camo's page) or of the attachment's
model (on an attachment's page). Each shows whether it takes the camo and
why. Click a name to select it. **Camo it** / **Leave bare** writes the
part's own say. **Selected: leave bare** / **Selected: camo** do it for
whatever is selected, and **Back to auto** clears them all. The preview
shows the result.

## Unlocked by level

With weapon levels on (`sv_weapon_xp`, `sv_weapon_unlocks`), an attachment
or camo can wait for the gun's level. The game's
`ReplicatedStorage.GlacierModules.WeaponLevels` says which, and when. The gunsmith dims
what isn't unlocked yet and refuses it. See
[WEAPON_LEVELS.md](WEAPON_LEVELS.md).

## Presets: your guns, set up once

A player sets up any gun loaded, not just the one in their hands, with
attachments and a camo. That is kept in their save for the whole game (the
`gunsmith` section), and a game mode gives it to them on that gun whenever
it hands them one. The Zombies lobby's **GUNSMITH** opens the list (any
mode: `Glacier.OpenGunsmith("presets")`, client). The same menu as N lists
every gun; pick one for its slots, camo, preview and numbers. Escape, Backspace
or B goes back to the list.

**Tabs.** The guns are listed in tabs by sort: Pistols, SMGs, Rifles,
Shotguns, LMGs, Snipers, Launchers, Special and Other, each with how many it
has, and only those with guns. A gun's sort is its `ammoType` (pistol, smg,
ar, shotgun, lmg, sniper); `special = true` puts it in Special; a gun that
fires a `projectile` is a Launcher; the rest are Other. `sort = "..."` in a
weapon module names its tab outright (one that is none of these gets a tab
of its own, after them). Click a tab, or Q / E (LB / RB on a controller).

**A game mode's own look.** `Glacier.OpenGunsmith("presets", theme)`
dresses the list as the mode's own: `title`, `font` (a font family, like
`"rbxasset://fonts/families/Oswald.json"`), `accent`, `panel`, `row`,
`chosen`, `text`, `dim`, `good`, `bad` (Color3s), `shade` and
`panelTransparency` (how much of what is behind shows),
`viewportTransparency`, `flat = true` (rows without boxes, a bar beside the
chosen one) and `upper = true` (names in capitals). Zombies' lobby uses its
own font and colours over its moving background. The gun in your hands (N)
is always in the engine's look.

A preset counts only what still fits, is for the player (`OnlyFor`) and is
unlocked at the gun's level. It is kept under the gun it was made from, so
an upgraded M4A1 takes the M4A1's.

A class can have a gun its own way (CREATE A CLASS, docs/HUB.md): three
attachments and a camo, for that class only. That goes before the preset for
as long as the class is on.

## For game modes

- `Glacier.GunWith(gun, attached, camo)` gives you the class, made the first
  time. Give it like any gun: `G.GiveWeapon(plr, G.GunWith("ak47", { optic = "RedDot" }))`.
- `Glacier.SetAttachments(plr, slot, attached, camo)` changes the gun in a
  slot past `sv_attachments` and `sv_camos`. `attached` is
  `{ [slot] = name | false }`; `camo` is a name, `false` (none) or `nil` (as
  it is).

- `Glacier.KittedGun(plr, class, camo)` is the class to give a player for
  `class`: their class's attachments for its gun on it, else their preset. `camo` goes over theirs (an
  upgraded gun's), and `false` means none. Zombies gives every gun through it.
- `Glacier.GunPreset(plr, gun)` returns their preset: `{ attached, camo }`
  or nil.

Put a mode's own rules (unlocks, prices) in front of these.

## What comes with the engine

**No attachments:** they are your packs' (and a place's own). A gun, a preset
or a class saved with one that is no longer in the game goes on without it.

**Camos**, in `src/ReplicatedStorage/GlacierContent/Camos`. They are the
engine's **examples** (`onlyFor = "examples"`): only the players in
`OnlyFor.EXAMPLES` see or use them. Take the line out to give one to everyone
(docs/PACKS.md, Only for some players):

- **Camos, still:** Woodland, Arctic, Digital, Tiger, Carbon Fibre, Damascus,
  Gold (engraved).
- **Camos, moving:** Hex Grid, Tide, Code Rain, Prism, Magma, Galaxy.

## Not here yet

- The left hand doesn't move to a foregrip. The animation still says where
  it is.
- Muzzle attachments (suppressors) aren't a slot yet.
