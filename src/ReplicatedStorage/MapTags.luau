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
--   behavior    true: the thing can carry a Behavior module the engine runs
--               (ReplicatedStorage.PropBehavior); the plugin offers to add one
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
		help = "A climbable volume, best a thin slab (0.6 deep) against the wall. It does not need to collide. You climb its broad faces, never its top; make its top level with the floor it leads to -- climbing out over it carries you onto that floor, and one sticking up past the floor can be climbed from behind.",
		system = "Physics",
		classes = { "BasePart" },
	},
	{
		name = "Water",
		label = "Water",
		help = "A swimmable volume: a pool, a tank, a flooded room (on a Model, every part of it). The server turns its collision and casts off, so you swim in it and bullets pass through. Make it look like water yourself: a transparent blue part. Terrain water swims too.",
		system = "Physics",
		classes = { "BasePart", "Model" },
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
		help = "Shows a use prompt when aimed at. What using it does is its Behavior module's OnUse (Add script), or whatever listens to Glacier.On(\"Used\"). It can need items, and use them up (UseRequires, UseConsumes).",
		system = "Interact",
		classes = { "BasePart", "Model" },
		behavior = true,
		attributes = {
			{ name = "UseVerb", type = "string", default = "Use", help = "The prompt's verb: [E] Open ..." },
			{ name = "UseLabel", type = "string", help = "What it is called in the prompt (the name when left out)." },
			{ name = "UseCooldown", type = "number", help = "Seconds before anyone can use it again (none when left out)." },
			{ name = "UseEnabled", type = "boolean", help = "false hides the prompt and refuses the use -- a script can switch it (a locked door)." },
			{ name = "UseRequires", type = "string", help = "Items needed to use it, and kept: \"Keycard\", \"Battery x2, Tape\". Counted in the hotbar and a pack's bag (Entropy Station's backpack)." },
			{ name = "UseConsumes", type = "string", help = "Items needed, and used up by the use: \"Fuse\", \"Scrap Metal x3\"." },
			{ name = "UseRequiresHeld", type = "boolean", help = "true: one of those items must be in hand, not only carried (hold the keycard to the reader)." },
			{ name = "UseDeniedText", type = "string", help = "What the player is told when short (\"Needs Keycard\" when left out)." },
		},
	},
	{
		name = "Destructible",
		label = "Destructible",
		help = "Takes damage from bullets and blasts and breaks at 0: it goes see-through and stops colliding, and throws shards (glass shatters, the rest crumbles). On a Model, every part breaks together. Its Behavior module can react (Add script).",
		system = "PropServer",
		classes = { "BasePart", "Model" },
		behavior = true,
		attributes = {
			{ name = "MaxHealth", type = "number", default = 100, help = "Damage it takes to break. A rifle shot is ~30; 1 breaks on any hit." },
			{ name = "BreakEffect", type = "string", options = { "auto", "shatter", "crumble", "vanish", "none" },
				default = "auto", help = "auto: glass or see-through shatters, the rest crumbles. none: nothing shown -- its script does it." },
			{ name = "RespawnTime", type = "number", default = 0, help = "Seconds until it is whole again; 0 stays broken until the map reloads." },
			{ name = "BreakSound", type = "string", help = "A sound id to play when it breaks (a glass or crumble sound when left out)." },
		},
	},
	{
		name = "NPCSpawner",
		label = "NPC spawner",
		help = "Where NPCs come from. When a player comes within ActivateRange it spawns Count of Kind on the ground under it (spread over the part, or SpreadRadius), facing its front (-Z, the arrow) -- where no player can see it happen, if it can. Respawn and DespawnAway decide what happens after. Hidden when the map loads.",
		system = "NPCSpawnerServer",
		classes = { "BasePart" },
		attributes = {
			{ name = "Kind", type = "string", required = true, help = "The NPC kind: soldier, zed, or any a pack defines (npc_list). The nearest name matches." },
			{ name = "Count", type = "number", default = 1, help = "The most it has alive at once. The dead never count: one that dies leaves a place for the next." },
			{ name = "ActivateRange", type = "number", default = 80, help = "Studs: a living player this close wakes it up." },
			{ name = "Respawn", type = "string", options = { "timer", "reactivate", "never" }, default = "timer",
				help = "timer: the dead trickle back, one per RespawnTime: each RespawnTime after it died, and RespawnTime after the one before (while someone is near; time away counts). reactivate: the dead come back on the next visit, after everyone has left. never: the dead stay dead until the map reloads." },
			{ name = "RespawnTime", type = "number", default = 60, help = "Seconds, for Respawn timer: after a death, and between one return and the next." },
			{ name = "SpawnUnseen", type = "boolean", default = true, help = "Wait until no player could see it happen: no clear line from their eyes, or not in front of them." },
			{ name = "UnseenTimeout", type = "number", default = 10, help = "Seconds it waits for an unseen moment before spawning anyway; 0 waits for ever." },
			{ name = "MinPlayerDistance", type = "number", default = 12, help = "Studs: never spawns closer than this to a player." },
			{ name = "DespawnAway", type = "boolean", default = true, help = "With nobody near the spawner or its NPCs for DespawnDelay, they are put away (not killed: no drops) and come back on the next visit." },
			{ name = "DespawnRange", type = "number", default = 0, help = "Studs that count as near, for staying awake and despawning; 0 is ActivateRange + 40." },
			{ name = "DespawnDelay", type = "number", default = 20, help = "Seconds of nobody near before they are put away." },
			{ name = "Weapon", type = "string", default = "", help = "A weapon class for each, instead of the kind's random pick." },
			{ name = "Team", type = "string", default = "", help = "A Team whose players they treat as friends." },
			{ name = "Roam", type = "number", default = -1, help = "Studs they stroll from where they spawned; -1 for the kind's own, 0 stands guard." },
			{ name = "Leash", type = "number", default = 0, help = "Studs they stray out of a fight; 0 for the kind's own." },
			{ name = "SpreadRadius", type = "number", default = 0, help = "Studs round the middle to spread them over; 0 uses the part's own footprint." },
			{ name = "Enabled", type = "boolean", default = true, help = "false: spawns nothing (what it has spawned stays). A script can switch it." },
			{ name = "AlwaysOn", type = "boolean", default = false, help = "Awake whether or not anyone is near, and never put away: for a fight that goes on by itself (an arena). Use Respawn timer." },
			{ name = "IgnorePlayers", type = "boolean", default = false, help = "Its NPCs never fight players -- not even one who shoots them -- only the NPCs they hunt. For an arena to watch." },
			{ name = "Drops", type = "boolean", default = true, help = "false: its NPCs leave nothing when they die (their kind's onDeath -- guns, loot -- is not run), so an endless fight does not bury the floor." },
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
