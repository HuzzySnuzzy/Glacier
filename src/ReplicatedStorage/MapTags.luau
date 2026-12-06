-- ModuleScript: ReplicatedStorage.MapTags
--
-- Every CollectionService tag a map can carry, and what it does, in one list.
-- Glacier Map Tools draws its tag toggles from this, so a system that starts
-- reading a new tag adds a line here and the editor offers it -- the plugin
-- does not have to be rebuilt to know about it.
--
-- `name` is the tag. A name ending in "*" is a family: "spawn_*" means
-- spawn_<TeamName>, and the editor offers one per team it can see.
--
-- The systems that read these keep their own copy of the string; this list
-- is what the editor knows, not where the engine looks it up. Keep the two in
-- step when renaming one.

return {
	{
		name = "spawn_any",
		label = "Spawn (any team)",
		help = "A spawn point every team may use. Players face the part's front (-Z) -- the editor draws an arrow. Hidden when the map loads.",
		system = "SpawnPointServer",
	},
	{
		name = "spawn_*",
		label = "Spawn",
		help = "Only this team spawns here, and it is tried before spawn_any.",
		system = "SpawnPointServer",
	},
	{
		name = "slope",
		label = "Clip brush",
		help = "On a WedgePart: the sloped face gets flush collision, so walking and surfing slide on the true slope rather than a stepped one.",
		system = "ClipBrush",
	},
	{
		name = "Ladder",
		label = "Ladder",
		help = "A climbable volume. It does not need to collide; you climb whichever face you are nearest.",
		system = "Physics",
	},
	{
		name = "LightGlare",
		label = "Light glare",
		help = "On a light, or the part holding one: a halo and streak on screen while you can see it. As strong as the light's Brightness (times r_glare_scale); a spot or surface light only glares at whoever it points at.",
		system = "Flares",
	},
	{
		name = "LensFlare",
		label = "Lens flare",
		help = "On a light, or the part holding one: lens ghosts across the screen when you look toward it. As strong as the light's Brightness (times r_flare_scale). Best kept for a few bright lights.",
		system = "Flares",
	},
	{
		name = "EntropyLoot",
		label = "Loot box (Entropy Station)",
		help = "Entropy Station pack: a container to search. Attributes: LootTable (storage, office, kitchen, medical), UseLabel, EntropySlots, RefillTime. Does nothing without the pack.",
		system = "Entropy Station pack",
	},
	{
		name = "EntropyCrafting",
		label = "Crafting station (Entropy Station)",
		help = "Entropy Station pack: recipes that need this station can be made near it. Set the Station attribute (\"Workbench\"). Does nothing without the pack.",
		system = "Entropy Station pack",
	},
	{
		name = "GlacierUse",
		label = "Usable (+use)",
		help = "Shows a use prompt when aimed at. UseVerb and UseLabel attributes set its text; a script still has to decide what using it does.",
		system = "Interact",
	},
	{
		name = "TrainingDummy",
		label = "Training dummy",
		help = "On a Model with a Humanoid and R6 parts: something to shoot. Takes hits by the part hit (head, torso, arms, legs) and gets back up sv_dummy_respawn seconds after it dies.",
		system = "DummyServer",
	},
}
