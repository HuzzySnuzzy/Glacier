# Regions

A region is a box in the world with a name, and its own lighting,
atmosphere, sky and ambience. Walk into it and your screen fades to its
look and your ears to its sound. A pack can show its name as you come in:
Entropy Station puts "THE OFFICE" across the top of the screen.

Regions are boxes given by **two corners**, not parts, so they can be any
size. A part cannot be over 2048 studs a side, but a region can cover a whole
district.

## Making them (Dev Tools, Regions tab)

- **Pick 2 corners**: click one corner in the viewport, then the opposite
  one. Two clicks at the same height (two spots on a floor) make a box
  `height` studs tall above them (20, the box next to the name). Corners at
  different heights are taken as they are.
- **Round selection**: a box round everything selected. Two small parts at
  opposite corners will do, or the building it is for.
- **Map default**: the map's own default region (see below).

New regions go in the **open map's** `Regions` folder (Maps tab: Open), so
they are saved, exported and loaded with it. With no map open they go in
`Workspace.Regions`.

Click a region in the list to edit it:

- **Display name**: what the place is called ("The Orbital District").
- **Priority**: where regions overlap, the higher one wins. On a tie the
  smaller one wins, so a room inside a district needs no priority.
- **Corners**: typed, re-picked (**Pick corners**), or **Fit to
  selection**. **Show it** points the camera at it.
- **Lighting**, **Atmosphere**, **Sky**, **Ambience**: one box per setting.
  Empty means not set. **Capture current** copies what the place looks like
  now into the region, so you can light the place with Studio's own
  properties and then capture it. **Clear all** empties a group.

Colours are typed as `r, g, b` (0 to 255) or `#rrggbb`. Ids can be a number,
`rbxassetid://...` or a pasted link.

While the panel is open every region is drawn as a blue wireframe box with
its name over it. The selected one is yellow and drawn on top.

## Seeing them in Studio

With a map open (or any region in Workspace), **Region looks in the view**
(on the Regions tab and under the open map on the Maps tab; on by default)
puts the lighting, atmosphere and sky of the regions where the Studio
camera is onto Lighting, as the game does in play: fly the camera through
the map and each place fades into its own look, the map's default under
them all. Ambience isn't played, and no power is out in Studio.

The place's own lighting is noted first (`ServerStorage.GlacierLightingBase`)
and comes back when you turn the preview off, close the map or unload the
plugin. Saved or played with the preview on, the place carries the note,
and the game puts the place's own lighting back from it as it starts -- so
the preview never becomes the place's. A Lighting property you change by
hand is left as you set it while the camera stays put (so **Capture
current** takes what you see), but to change the place's own Lighting, turn
the preview off first: it is put back when the preview stops.

## The default region

Under every region there is a default:

1. **The map's default**: a region marked *map default*, with no box, that
   covers the whole map (made with **Map default**, or **Make map default**
   on an existing one). The loaded map's own comes first; one left anywhere
   else in Workspace (made with no map open, in `Workspace.Regions`) is
   under it, never in its place.
2. **The engine's default**: `ReplicatedStorage.GlacierContent.DefaultRegion`, under every
   map. Its ambience loop is `rbxassetid://9112795400`, at volume 0.5; its
   one-shots ship empty. Change them on the Regions tab (it is first in the
   list). It lives in the repo
   (`src/ReplicatedStorage/GlacierContent/DefaultRegion.model.json`), so **Export
   DefaultRegion...** and save the file over it, or a rebuild puts the empty
   one back.

## How a value is chosen

Each setting separately, from the top of the stack where your camera is:

1. the regions you are in, by priority, then smallest first
2. the map's default (the loaded map's own, then any other in Workspace)
3. the engine's default
4. none of them sets it: the place's own value, left alone

So a room that only sets its lighting keeps the district's ambience, and a
district that sets no ambience plays the default's. A region that sets no
display name takes the name of the region under it.

## What it does on screen

On your own client only (`Player/RegionFX`):

- **Lighting, atmosphere, sky**: faded over `cl_region_fade` seconds (2).
  Colours and numbers fade; `ClockTime` takes the short way round midnight;
  switches and textures change at once. A setting a region took over goes
  back to the place's value when you leave. If the server changes it in the
  meantime (a light preset), that becomes the value to go back to. If the
  place has no Atmosphere or Sky, one is made for the region and removed
  again after.
- **Ambience**: the loop crossfades when it changes. Two regions sharing a
  loop carry it on without a restart. Every `OneShotMin` to `OneShotMax`
  seconds (20 to 45), one of the `OneShots` ids plays (comma separated).
  Volume is the region's times `cl_ambience_volume` (Options, Audio:
  Ambience) times the master volume.
- **The name**: `Regions.Changed` fires `(displayName, region)` when it
  changes. Entropy Station shows it (`cl_entropy_region_titles`,
  `cl_entropy_region_cooldown`).

| Setting | Default | |
|---|---|---|
| `cl_regions` | 1 | 0: no region looks or ambience |
| `cl_region_fade` | 2 | seconds from one region's look to the next |
| `cl_ambience_volume` | 1 | ambience volume, times the master volume |

`region_info` (console) prints the stack where you are and which region each
setting comes from.

### Weather over it

`Glacier.SetWeather(spec)` (server) rolls a weather in on every screen, over
whatever the region or the place has; `SetWeather(nil)` rolls it back out.
One at a time, the last set wins (`Player/Weather`):

```lua
G.SetWeather({
	fog = { density = 0.82, offset = 0.08, haze = 2.8, glare = 0,   -- the Atmosphere's
		color = Color3.fromRGB(196, 214, 228), decay = Color3.fromRGB(120, 142, 162) },
	ground = { color = Color3.fromRGB(214, 228, 240), amount = 1.3 },  -- mist along the floor
	rain = { amount = 1.6, color = Color3.fromRGB(188, 202, 220) },    -- falling rain (0-3)
	frost = { amount = 1 },     -- everyone and their guns freeze over (0-1)
	clouds = { cover = 0.9, density = 0.8, color = Color3.fromRGB(150, 160, 172) },  -- the sky closes over
	wind = { add = 14, gust = 0.7 },   -- studs a second harder than the map's own, and how much it gusts
	fadeIn = 12, fadeOut = 9,   -- seconds
})
G.SetWeather("downpour")   -- or one by name: rain, downpour, snow, fog, freeze
```

- **fog**: the Atmosphere taken toward these values, eased in (slow to
  start, slow to settle) over `fadeIn` and back over `fadeOut`. Leave a
  field out to keep the region's. A region you walk into meanwhile fades
  underneath, and the fog stays over it; when the weather is gone,
  everything is as the region has it. With no Atmosphere in the place, one
  is made for the weather and removed after.
- **ground**: banks of mist drifting slowly along the floor round the
  camera, thickening as the weather comes in (`amount` 0-3).
  `cl_weather_ground 0` (Options, Advanced, World: Ground fog) keeps the
  distance fog only.

- **clouds**: the sky closed over with the weather's own (`cover`, `density`
  0-1, `color`), over the Clouds in Workspace's Terrain and back to them after.
  A place with none has some made for the weather, and taken away with it. Sun
  glare goes behind them. The Clouds group of a region's fields is what a map
  (its default region) or a part of it has in clear weather.
- **wind**: how much harder it blows (`add`, studs a second), or `times` the
  map's own (0.3 for a fog, which lies still), and how much it gusts (`gust`,
  0-1). See Wind, below.
- **rain** (`Player/Rain`): falls onto whatever is under the open sky -- a
  roof, the ground -- so it stays out of rooms and is seen from inside
  them. It splashes round you, and drops land on your lens while no roof is
  over you: glass ones before the camera, bending what is behind them, that
  cling, join, run and dry (`GlacierModules/LensDrops`; `r_rainlens_clear`,
  `r_rainlens_bulge`; the bending needs a high graphics level). It is heard
  (SoundKeys' `rain_loop`), duller indoors. Your arms and gun get wet out in it
  (`Player/Wetness`): darker, shinier, beaded, dripping, and dry again under a
  roof (`cl_weather_wet`). In third person your body does. **Everyone else** --
  players, NPCs, corpses, their guns -- only with `avi_weather 1`
  (Options, World: Everyone wet and frozen; off unless a player wants it).
  Water does the same to what goes into it, in any weather (docs/WATER.md).
  Beads gather drop by drop where the game allows live pictures
  (docs/ATTACHMENTS.md, What moving costs); where it doesn't they come all at
  once on something wet enough.
  Its pictures are `assets/rain` (made by
  `tools/make_rain_textures.py`): upload them and paste the ids into
  `GlacierModules/RainImages`; one without an id isn't drawn. For each
  player: `cl_weather_rain`, `cl_weather_lens` (0-2, Options, Advanced,
  World).
- **snow**: rain is snow wherever it is 0 degrees or under, and some of each
  from 3 down to there (Gravity, warmth and air, below): flakes drifting
  through the air, silent, with no splash, nothing on the lens and nobody wet.
  It goes by what it lands on, so it snows in a cold valley while it rains
  beside it, and a freezer indoors changes nothing out of doors. A weather with
  a hard `frost` of its own (0.65 and up; some of it from 0.3) snows on a map of
  any warmth, from its first flake to its last, unless it is hot there: that is
  the one named `snow`, and the Tycoon's blizzard. Its picture is `snow` in
  `GlacierModules/RainImages` (`assets/rain/snow.png`); without an id plain
  round flakes fall instead. `cl_weather_rain` is how thick, as for rain.
- **frost** (`Player/Wetness`): your arms and gun freeze over (everyone's
  bodies too with `avi_weather 1`), wherever
  they are, about half as far under a roof: paler, ice crystals growing
  across them, cold air sinking off them. Beads of rain on them freeze
  under it. Firing warms a gun, and the frost draws back from it; out of the
  cold it melts and leaves them wet. The frozen's own view frosts at the
  edges (`Player/FrostEdge`), and clears while they aim through a scope. Its
  pictures are `assets/frost` (`tools/make_frost_textures.py`), their ids
  `frost` and `frostedge` in `GlacierModules/RainImages`; without them there
  is only the paleness and the cold air. For each player:
  `cl_weather_frost` (0-2, Options, World: Frost). `weather freeze` tries it.
- **breath** (`Player/Breath`): a small cloud out of the mouth of everybody near
  -- players, bots, NPCs, you in first person -- each time they breathe out: slow
  standing about, fast and hard after a run and for a while once they stop
  (`GlacierModules/Breathing`). The wind takes it. It shows wherever it is under 10
  degrees, more the colder, and in a weather with `frost` wherever that is not a hot
  room. None from the dead (an NPC of the zombie faction, unless its kind says
  `breath = true`, [NPC.md](NPC.md)), under water, or where there is no air; a puppet
  with the attribute `Breath` false has none either. Its picture is the gun smoke's
  (`puff` in `GlacierModules/WeaponFXImages`). For each player: `avi_breath` (0-2,
  Options, World: Breath in the cold).
- **by name**: `GlacierModules/WeatherKinds` holds them; add your own.
  `weather <name>` (console, cheats) tries one; `weather clear` ends it.
- One weather after another blends straight across.

**A map's own weather**: its `Weather` attribute (Dev Tools' Maps tab), one
of those names. Zombies plays the whole map in it, but for a special round
with a weather of its own; the map's comes back after.

`weather_info` (console) shows the weather set and how far it has rolled
in. Zombies' Ice Round brings a dense freezing fog, and frost, this way.
`Glacier.WeatherNow()` (either side) says what it is out of doors: `name`,
`rain` (how much falls), `snow` (how much of that is snow, 0-1),
`temperature`, `wind` and `windDirection`. A map that is unloaded takes its weather with it.

**To try it:** Dev_Baseplate has a board of buttons ahead of the spawns
(`WeatherPanel`). Shoot one, or press use on it: clear, rain, downpour or fog
on top; colder, freezing, normal, hot or warmer under it; the map's own wind,
calm, a breeze or a gale at the bottom. Rain and FREEZING is snow. Each button is
a part with a `Weather`, `Temperature`, `Step` or `Wind` attribute, so a copy with
another value is a new one.

### Wind

There is always some: a light breeze where nothing says otherwise. A map's own is
its default region's `World_Wind` (studs a second) and `World_WindDirection`
(toward where, in degrees: 0 north, -Z, up on the minimap; 90 east, +X), in Dev
Tools' Regions tab under World; a region inside it can have another (a canyon, a
still hall). A wind set in Studio (Workspace, AirProperties, GlobalWind) counts as
the place's own where no region has one.

| Speed | |
|---|---|
| 0 | still air |
| 4 | a light breeze: what there is when nothing sets it |
| 12 | a breeze: it starts to be heard |
| 18 | windy: a downpour over a light breeze |
| 30 and over | a gale |

Weather adds to it (`rain` 5, `downpour` 14, `snow` 3, `freeze` 2; `fog` takes
most of it away). It gusts and veers by the game's clock, the same on every screen
and slowed with it (`GlacierModules/Wind`). `Player/Wind` puts it on the screen:

- `Workspace.GlobalWind` follows it, which moves terrain grass, the clouds, and
  any emitter of yours with `WindAffectsDrag` on and some `Drag`.
- Rain and snow slant with it, and stay out of what stands downwind.
- Smoke off a barrel and a muzzle, dust, leaves, embers, a rocket's trail and a
  blast's smoke are carried by it, by where they are: all of it in the open, less
  close behind a wall, some on a porch, next to none in a room. For an effect of
  your own: `Wind.Blow(emitter, point, share)` as it is let go (0.5: by the end of
  its life it goes at half the wind).
- It is heard (SoundKeys' `wind_loop`) from a breeze up, low and dull indoors.

`Glacier.SetWind(speed, direction)` (server), or `wind 20 90` in the console
(cheats), sets the whole map's until the map goes, and no weather adds to it;
`SetWind(nil)` or `wind clear` gives it back. A region with a wind of its own keeps
it. For each player: `cl_weather_wind` (0-2, Options, World: Wind; 0 still air).

## Gravity, warmth and air

The **World** group is not a look, so nothing fades. The engine reads it
where each player and NPC is:

| Field | |
|-------|---|
| `World_Gravity` | gravity times this: 1 normal, 0.16 the Moon, 0 none. Players, NPCs and cars all follow it. At 0 a jump keeps rising until it meets something. |
| `World_Temperature` | how warm it is, in degrees Celsius. 21 is comfortable, and what everywhere is until a region says otherwise. |
| `World_Wind`, `World_WindDirection` | how hard the wind blows, in studs a second, and toward where, in degrees (Wind, above). |
| `World_Oxygen` | false: no air. Entropy Station spends your breath as it does under water, then you suffocate. |

From code: `Regions.GravityAt(point)`, `Regions.TemperatureAt(point)`,
`Regions.OxygenAt(point)`. The debug HUD's region row shows them where you
are.

**What a temperature does** (`GlacierModules/Temperature`), by degrees between
these:

| | |
|---|---|
| -10 and under | bodies, arms and guns freeze over all the way, the edges of your view with them; barrels cool fastest |
| 0 and under | rain is snow (sleet from 3) |
| 5 | the frost starts, from here down |
| 10 | people's breath starts to show, from here down; all of it from 0 |
| 21 | comfortable: nothing |
| 30 | the heat starts, from here up |
| 50 and over | the light is warm, air rises off the floor (`Player/Heat`); barrels cool at half the pace, wet and frost are soon gone, and a cold weather's frost stays off |

A cold region freezes who is in it under a roof as much as out of doors (it is
the room that is cold), and firing warms a gun there as it does in the weather.
A region inside another that sets none has the outer one's, so a heated hut in
the snow needs its own. It hurts nobody: put a `Trigger` with `HurtPerSecond`
over it for that ([MOVERS.md](MOVERS.md)). For each player: `cl_weather_frost`
and `cl_weather_heat` (0-2, Options, World: Frost, Heat), and `avi_breath`.

**The whole map warmer or colder, while it is played:**
`Glacier.SetTemperature(-15)` (server), or `temperature -15` in the console
(cheats). It stands in for the map's default region; a region with a
temperature of its own keeps it. `Glacier.SetTemperature(nil)`, or
`temperature clear`, puts it back, and so does loading another map.

## Power

The **Power** group is not a look either:

| Field | |
|-------|---|
| `Power_Grid` | the power grid the place is on: a code shared by every region on that grid. Cut the grid and all of them lose power together. A region inside another is on its grid unless it sets its own. |
| `Power_Dark` | how much darker the place looks to players in it while its grid is off: 0 not at all, 1 black (0.7). |

See [POWER.md](POWER.md).

## Examples

- Dev_Baseplate: `The Pool` over the water demo, in blue light; in
  WorldDemo, the Moon Yard (gravity 0.16), a near-zero-gravity room (0.05),
  a vented room with no air, a freezer (-20) and a boiler room (55).
- Entropy Station's outpost: `The Yard` (the map's default), and `The
  Office`, `The Kitchen` and `The Storeroom` inside each building, dimmer
  indoors. Every ambience id is empty, for you to fill in.

## From code

```lua
local Regions = require(game.ReplicatedStorage.GlacierModules.Regions)
Regions.NameAt(point)          -- "The Office", and the region that names it
Regions.Stack(point)           -- the regions there, top first, defaults last
Regions.Value(stack, "Lighting_FogEnd")
Regions.Changed:Connect(function(name, region) end)   -- client: where you are
Glacier.RegionAt(playerOrPoint) -- the name, either side
Glacier.TemperatureAt(playerOrPoint) -- degrees Celsius, either side
```

A region is a `Configuration` tagged `GlacierRegion` with `Min`/`Max`
(Vector3) attributes, or `IsDefault`. Every setting is an attribute, listed
in `ReplicatedStorage.GlacierModules.RegionFields`. A field added there shows up in the
plugin and is applied by RegionFX.
