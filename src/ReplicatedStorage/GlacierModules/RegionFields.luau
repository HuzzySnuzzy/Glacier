-- ModuleScript: ReplicatedStorage.GlacierModules.RegionFields
--
-- WHAT A REGION CAN SET, as data and nothing else: read by the engine
-- (ReplicatedStorage.GlacierModules.Regions, Player/RegionFX) and by Glacier Dev Tools'
-- Regions tab, which draws its editor from this list -- so a field added
-- here shows up in the plugin without the plugin changing. No requires, no
-- side effects: the plugin requires a copy of it.
--
-- A REGION is a Configuration tagged `GlacierRegion` (in a map's `Regions`
-- folder, or anywhere in Workspace), its settings attributes on it:
--
--   DisplayName   what it is called where it is shown ("The Office")
--   Min, Max      opposite corners, world space (Vector3): an axis-aligned
--                 box, any size -- no part size limit
--   Priority      where regions overlap, the higher wins; then the smaller
--   IsDefault     true: no box; covers the whole map, under every region
--
-- and any of the fields below. A field left out (or an empty id) is not set:
-- the value comes from the next region down the stack -- the map's default
-- region, then the engine's (ReplicatedStorage.GlacierContent.DefaultRegion), then the
-- place's own Lighting.
--
-- Each field: attr (the attribute), prop (the property it drives on its
-- group's target), type ("number" | "Color3" | "boolean" | "string" |
-- "content" -- an asset id), help. A group with `world = true` is not a
-- look: nothing is faded or captured for it -- the engine reads its fields
-- where it needs them (Regions.GravityAt, Regions.TemperatureAt, Regions.OxygenAt, Power.GridAt).

return {
	TAG = "GlacierRegion",
	DEFAULT_ATTR = "IsDefault",
	FOLDER = "Regions",          -- the folder a map keeps its regions in
	ENGINE_DEFAULT = "DefaultRegion",   -- ReplicatedStorage.<this>

	groups = {
		{
			name = "Lighting", target = "Lighting",
			help = "Lighting's own properties, faded into over cl_region_fade.",
			fields = {
				{ attr = "Lighting_Ambient", prop = "Ambient", type = "Color3", help = "Light where the sky does not reach." },
				{ attr = "Lighting_OutdoorAmbient", prop = "OutdoorAmbient", type = "Color3", help = "Light where it does." },
				{ attr = "Lighting_Brightness", prop = "Brightness", type = "number", help = "Of the sun and moon." },
				{ attr = "Lighting_ClockTime", prop = "ClockTime", type = "number", help = "0 to 24. Fades the short way round." },
				{ attr = "Lighting_ExposureCompensation", prop = "ExposureCompensation", type = "number" },
				{ attr = "Lighting_ColorShift_Top", prop = "ColorShift_Top", type = "Color3" },
				{ attr = "Lighting_ColorShift_Bottom", prop = "ColorShift_Bottom", type = "Color3" },
				{ attr = "Lighting_EnvironmentDiffuseScale", prop = "EnvironmentDiffuseScale", type = "number" },
				{ attr = "Lighting_EnvironmentSpecularScale", prop = "EnvironmentSpecularScale", type = "number" },
				{ attr = "Lighting_FogColor", prop = "FogColor", type = "Color3" },
				{ attr = "Lighting_FogStart", prop = "FogStart", type = "number" },
				{ attr = "Lighting_FogEnd", prop = "FogEnd", type = "number" },
				{ attr = "Lighting_GlobalShadows", prop = "GlobalShadows", type = "boolean" },
			},
		},
		{
			name = "Atmosphere", target = "Atmosphere",
			help = "The Atmosphere in Lighting (made for the region if the place has none).",
			fields = {
				{ attr = "Atmosphere_Density", prop = "Density", type = "number", help = "0 to 1: how thick." },
				{ attr = "Atmosphere_Offset", prop = "Offset", type = "number" },
				{ attr = "Atmosphere_Color", prop = "Color", type = "Color3" },
				{ attr = "Atmosphere_Decay", prop = "Decay", type = "Color3" },
				{ attr = "Atmosphere_Glare", prop = "Glare", type = "number" },
				{ attr = "Atmosphere_Haze", prop = "Haze", type = "number" },
			},
		},
		{
			name = "Sky", target = "Sky",
			help = "The Sky in Lighting (made for the region if the place has none). Textures change at once; numbers fade.",
			fields = {
				{ attr = "Sky_SkyboxBk", prop = "SkyboxBk", type = "content" },
				{ attr = "Sky_SkyboxDn", prop = "SkyboxDn", type = "content" },
				{ attr = "Sky_SkyboxFt", prop = "SkyboxFt", type = "content" },
				{ attr = "Sky_SkyboxLf", prop = "SkyboxLf", type = "content" },
				{ attr = "Sky_SkyboxRt", prop = "SkyboxRt", type = "content" },
				{ attr = "Sky_SkyboxUp", prop = "SkyboxUp", type = "content" },
				{ attr = "Sky_SunTextureId", prop = "SunTextureId", type = "content" },
				{ attr = "Sky_MoonTextureId", prop = "MoonTextureId", type = "content" },
				{ attr = "Sky_StarCount", prop = "StarCount", type = "number" },
				{ attr = "Sky_SunAngularSize", prop = "SunAngularSize", type = "number" },
				{ attr = "Sky_MoonAngularSize", prop = "MoonAngularSize", type = "number" },
				{ attr = "Sky_CelestialBodiesShown", prop = "CelestialBodiesShown", type = "boolean" },
			},
		},
		{
			name = "Clouds", target = "Clouds",
			help = "The Clouds in Workspace's Terrain (made for the region if the place has none). Bad weather brings its own over them.",
			fields = {
				{ attr = "Clouds_Cover", prop = "Cover", type = "number", help = "0 to 1: how much of the sky they hide." },
				{ attr = "Clouds_Density", prop = "Density", type = "number", help = "0 to 1: how thick, and how dark underneath." },
				{ attr = "Clouds_Color", prop = "Color", type = "Color3" },
			},
		},
		{
			name = "World", target = "World", world = true,
			help = "How the place behaves for whoever is in it, rather than how it looks. Read where each player or NPC is.",
			fields = {
				{ attr = "World_Gravity", prop = "Gravity", type = "number", help = "Gravity times this: 1 normal, 0.16 the Moon, 0 none -- you float, and a jump keeps rising until it meets something." },
				{ attr = "World_Temperature", prop = "Temperature", type = "number", help = "Degrees Celsius. 21 is comfortable, and what a place is when nothing sets it. Below 5 people and guns in it frost over, all the way at -10; above 30 it is hot, most at 50: a warm light, air rising off the floor, barrels slow to cool, frost and wet soon gone. It hurts nobody: a Trigger with HurtPerSecond does." },
				{ attr = "World_Wind", prop = "Wind", type = "number", help = "How hard the wind blows, in studs a second: 0 still air, 4 a light breeze (what a place has when nothing sets it), 12 a breeze, 20 windy, 30 a gale. It moves the grass and the clouds, slants rain and snow, and carries smoke and dust -- hardly at all under a roof. Bad weather blows harder on top of it." },
				{ attr = "World_WindDirection", prop = "WindDirection", type = "number", help = "Which way it blows, in degrees: 0 north (up on the minimap, -Z), 90 east (+X). 115 when nothing sets it." },
				{ attr = "World_Oxygen", prop = "Oxygen", type = "boolean", help = "false: no air. Breathing is as under water (Entropy Station: breath runs down, then you suffocate)." },
			},
		},
		{
			name = "Power", target = "Power", world = true,
			help = "Which power grid the place is on. Every region with the same grid code loses power together (Power, PowerServer).",
			fields = {
				{ attr = "Power_Grid", prop = "Grid", type = "string", help = "The grid's code: \"B\", \"Lab-2\". Shared by every region on that grid; a region inside another is on its grid unless it sets its own. Empty: on no grid, always powered." },
				{ attr = "Power_Dark", prop = "Dark", type = "number", help = "How much darker the place looks to players in it while its grid is off: 0 not at all, 1 black (0.7)." },
			},
		},
		{
			name = "Ambience", target = "Ambience",
			help = "Sound for the place: a loop, crossfaded between regions, and now and then a one-shot from a list. A region that sets none plays the default region's.",
			fields = {
				{ attr = "Ambience_Loop", prop = "Loop", type = "content", help = "A sound id, looped." },
				{ attr = "Ambience_LoopVolume", prop = "LoopVolume", type = "number", help = "0 to 1 (0.5)." },
				{ attr = "Ambience_OneShots", prop = "OneShots", type = "string", help = "Sound ids, comma separated: one at random every so often." },
				{ attr = "Ambience_OneShotMin", prop = "OneShotMin", type = "number", help = "Seconds between them, at least (20)." },
				{ attr = "Ambience_OneShotMax", prop = "OneShotMax", type = "number", help = "...and at most (45)." },
				{ attr = "Ambience_OneShotVolume", prop = "OneShotVolume", type = "number", help = "0 to 1 (0.5)." },
			},
		},
	},
}
