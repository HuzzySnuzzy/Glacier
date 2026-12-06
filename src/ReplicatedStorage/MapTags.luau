-- ModuleScript: ReplicatedStorage.MapTags
--
-- Every CollectionService tag the ENGINE reads, and what it does, in one
-- list. Glacier Dev Tools (plugin/) draws its Tag tab from this -- toggles,
-- help, and an editor for each tag's attributes -- and its Check tab tests
-- tagged things against it. A system that starts reading a new tag adds a
-- line here and the plugin offers it, without being rebuilt.
--
-- A PACK lists its own tags the same way, in a `MapTags` module at its top
-- level (Packs/Entropy_Station/MapTags.luau is one); the plugin reads both.
--
--   name        the tag. Ending in "*" makes a family: "spawn_*" means
--               spawn_<TeamName>, offered once per team the place has.
--   label       what the plugin calls it
--   help        what it does
--   system      who reads it
--   classes     what it works on ({ "BasePart" }, { "Model" }, ...); the
--               Check tab flags anything else carrying it
--   attributes  what it reads off the tagged thing, each
--                 { name, type = "string" | "number" | "boolean",
--                   options = { ... } (a fixed set of values),
--                   default = (set when the tag is added),
--                   required = true (Check flags it missing), help }
--
-- The systems that read these keep their own copy of the strings; this list
-- is what the tools know, not where the engine looks them up. Keep the two
-- in step when renaming one.

return {
	{
		name = "spawn_any",
		label = "Spawn (any team)",
		help = "A spawn point every team may use. Players face the part's front (-Z) -- the editor draws an arrow. Hidden when the map loads.",
		system = "SpawnPointServer",
		classes = { "BasePart" },
	},
	{
		name = "spawn_*",
		label = "Spawn",
		help = "Only this team spawns here, and it is tried before spawn_any.",
		system = "SpawnPointServer",
		classes = { "BasePart" },
	},
	{
		name = "slope",
		label = "Clip brush",
		help = "On a WedgePart: the sloped face gets flush collision, so walking and surfing slide on the true slope rather than a stepped one.",
		system = "ClipBrush",
		classes = { "WedgePart" },
	},
	{
		name = "Ladder",
		label = "Ladder",
		help = "A climbable volume. It does not need to collide; you climb whichever face you are nearest.",
		system = "Physics",
		classes = { "BasePart" },
	},
	{
		name = "LightGlare",
		label = "Light glare",
		help = "On a light, or the part holding one: a halo and streak on screen while you can see it. As strong as the light's Brightness (times r_glare_scale); a spot or surface light only glares at whoever it points at.",
		system = "Flares",
		classes = { "Light", "BasePart" },
	},
	{
		name = "LensFlare",
		label = "Lens flare",
		help = "On a light, or the part holding one: lens ghosts across the screen when you look toward it. As strong as the light's Brightness (times r_flare_scale). Best kept for a few bright lights.",
		system = "Flares",
		classes = { "Light", "BasePart" },
	},
	{
		name = "GlacierUse",
		label = "Usable (+use)",
		help = "Shows a use prompt when aimed at. UseVerb and UseLabel attributes set its text; a script still has to decide what using it does.",
		system = "Interact",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "UseVerb", type = "string", default = "Use", help = "The prompt's verb: [E] Open ..." },
			{ name = "UseLabel", type = "string", help = "What it is called in the prompt (the name when left out)." },
		},
	},
	{
		name = "TrainingDummy",
		label = "Training dummy",
		help = "On a Model with a Humanoid and R6 parts: something to shoot. Takes hits by the part hit (head, torso, arms, legs) and gets back up sv_dummy_respawn seconds after it dies.",
		system = "DummyServer",
		classes = { "Model" },
	},
}
