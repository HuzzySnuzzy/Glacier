-- ModuleScript: ReplicatedStorage.GlacierModules.MapTags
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
--                 { name, type = "string" | "number" | "boolean" | "vector",
--                   options = { ... } (a fixed set of values),
--                   default = (set when the tag is added),
--                   required = true (Check flags it missing), help,
--                   link = "<tag>" (it names things carrying that tag, by
--                     their Name: the Tag tab offers their names to pick
--                     from, the debug view draws a line to each, Check
--                     flags a name that matches none),
--                   list = true (several, comma separated),
--                   nearest = true (left empty, the nearest one is used --
--                     the debug view draws that line dimmer) }
--   behavior    true: the thing can carry a Behavior module the engine runs
--               (ReplicatedStorage.GlacierModules.PropBehavior); the plugin offers to add one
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
		name = "MenuCamera",
		label = "Menu camera",
		help = "What the main menu's camera circles before you have spawned (the join screen): it goes slowly round this part, the game blurred behind the menu. Make it invisible and not solid; it is hidden in play. Once you are alive the camera circles you instead.",
		system = "MenuCam",
		classes = { "BasePart" },
		attributes = {
			{ name = "MenuRadius", type = "number", help = "Studs from the part the camera goes round. Left out, as far as the room round it allows (up to 35)." },
			{ name = "MenuHeight", type = "number", help = "Studs above it the camera rides (it rises and falls a little about this). Left out, by the distance, under the ceiling." },
			{ name = "MenuSpeed", type = "number", help = "Degrees a second round (the player's cl_menu_cinematic_speed, 5, when left out)." },
		},
	},
	{
		name = "AmmoBox",
		label = "Ammo box",
		help = "A pickup of one ammo class: [E] Take Rifle Ammo x30. The rounds go in the player's pool of that class (every gun with that ammoType reloads from it), no further than they can carry; what does not fit stays in the box. An empty box hides until AmmoRespawn.",
		system = "AmmoServer",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "AmmoType", type = "string", default = "ar", required = true,
				help = "The class: pistol, smg, ar, shotgun, lmg, sniper -- or one a pack's Ammo module adds." },
			{ name = "AmmoAmount", type = "number", help = "Rounds in it (the class's box size when left out: 30 rifle, 8 shells...)." },
			{ name = "AmmoRespawn", type = "number", help = "Seconds before an emptied box is full again (never when left out)." },
		},
	},
	{
		name = "slope",
		label = "Clip brush",
		help = "On a WedgePart: the sloped face gets flush collision, so walking and surfing slide on the true slope rather than a stepped one. The wedge stays as the look (no collision of its own), anchored in play if it isn't.",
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
		name = "PlayerOnlyClip",
		label = "Player-only clip",
		help = "A wall only players bump into: NPCs walk through it, and rounds, the camera, ragdolls and dropped things pass through it (on a Model or Folder, every part of it). Make it invisible yourself (Transparency 1). As Source's playerclip. (A prop's PlayerClip brush is different: it stops NPCs too.)",
		system = "Movement",
		classes = { "BasePart", "Model", "Folder" },
	},
	{
		name = "NPCClip",
		label = "NPC clip",
		help = "A wall only NPCs bump into, and route round: players walk through it, and rounds, the camera, ragdolls and dropped things pass through it; NPCs still see and shoot through it. Make it invisible yourself (Transparency 1). As Source's npcclip.",
		system = "Movement",
		classes = { "BasePart", "Model", "Folder" },
	},
	{
		name = "SeeThrough",
		label = "See-through",
		help = "NPCs see through it, as if it were not there, though it still stops them walking: glass, a fence of bars, a barricade's window. (Rounds go through whatever has the PlayerClip attribute or no collision.)",
		system = "NPCs",
		classes = { "BasePart", "Model", "Folder" },
	},
	{
		name = "LightGlare",
		label = "Light glare",
		help = "On a light, or the part holding one: a glow, starburst rays and a streak on screen while you can see it. As strong as the light's Brightness (times r_glare_scale); a spot or surface light glares most at whoever it points at. Its pictures are in ReplicatedStorage.GlacierModules.FlareImages.",
		system = "Flares",
		classes = { "Light", "BasePart" },
		attributes = {
			{ name = "FlareStyle", type = "string", options = { "default", "anamorphic", "soft" }, help = "default; anamorphic (a long blue streak and wide ghosts, as a cinema lens); soft (glow and faint ghosts only, for a lamp that should not dazzle)." },
			{ name = "GlareSize", type = "number", help = "How big its glare is (1)." },
			{ name = "GlareRays", type = "boolean", help = "false: no starburst rays." },
		},
	},
	{
		name = "LensFlare",
		label = "Lens flare",
		help = "On a light, or the part holding one: lens ghosts across the screen when you look toward it, and a rainbow halo when you look right at it. As strong as the light's Brightness (times r_flare_scale). Best kept for a few bright lights. FlareStyle (on the light or this) changes its look.",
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
			{ name = "UseVerb", type = "string", default = "Use", help = "The prompt's verb: Press E to open ..." },
			{ name = "UseLabel", type = "string", help = "What it is called in the prompt (the name when left out)." },
			{ name = "UseCooldown", type = "number", help = "Seconds before anyone can use it again (none when left out)." },
			{ name = "UseEnabled", type = "boolean", help = "false hides the prompt and refuses the use -- a script can switch it (a locked door)." },
			{ name = "UseRequires", type = "string", help = "Items needed to use it, and kept: \"Keycard\", \"Battery x2, Tape\". Counted in the hotbar and a pack's bag (Entropy Station's backpack)." },
			{ name = "UseConsumes", type = "string", help = "Items needed, and used up by the use: \"Fuse\", \"Scrap Metal x3\"." },
			{ name = "UseRequiresHeld", type = "boolean", help = "true: one of those items must be in hand, not only carried (hold the keycard to the reader)." },
			{ name = "UseDeniedText", type = "string", help = "What the player is told when short (\"Needs Keycard\" when left out)." },
			{ name = "CallMover", type = "string", help = "A CALL BUTTON: the name of a toggle mover (the nearest of that name) that using this sends -- or an ObjectValue child named Mover pointing at it." },
			{ name = "MoverGoTo", type = "number", help = "A call button sends it to 0 (home) or 1 (the far end) -- or to its other end when left out." },
			{ name = "MoverUnlock", type = "boolean", help = "A call button that unlocks a locked mover (a security console); with MoverGoTo it sends it on too." },
			{ name = "SaveState", type = "boolean", help = "The world's save keeps the attributes named in SaveAttributes, and puts them back (its Behavior's server.OnRestore then runs)." },
			{ name = "SaveAttributes", type = "string", help = "With SaveState: which of its attributes are kept, \"On\" or \"On, Locked\"." },
			{ name = "SaveId", type = "string", help = "With SaveState: the name it is kept under. Left out, it is where it is in the world (Workspace.Map.Wing.Switch); give one when two things share a name and place." },
			{ name = "NeedsPower", type = "boolean", help = "Refused while its power grid is off (\"No power\"): a keycard reader, a lift button, a vending machine. Its grid is its region's (or PowerGrid)." },
			{ name = "PowerGrid", type = "string", help = "The power grid it is on, when not its region's." },
			{ name = "PowerDeniedText", type = "string", help = "What it says with no power (\"No power\")." },
		},
	},
	{
		name = "JumpPad",
		label = "Jump pad",
		help = "Throws whoever steps on it along an arc to where it lands: its Landing attachment, the flight bent by Curve1 and Curve2 (Dev Tools: New jump pad makes all three; the debug view draws the flight). At once, or after standing on it a while (Charge), then live a while (ActiveFor). Children named JumpPadFX switch on while it charges and is live.",
		system = "JumpPadServer, Player/JumpPadRide",
		classes = { "BasePart" },
		attributes = {
			{ name = "Who", type = "string", options = { "Both", "Players", "NPCs" }, default = "Both", help = "Who it throws." },
			{ name = "Time", type = "number", default = 1.2, help = "Seconds the flight takes." },
			{ name = "Charge", type = "number", default = 0, help = "Seconds someone must stand on it before it goes (0: at once, the moment they step on)." },
			{ name = "ActiveFor", type = "number", default = 0, help = "Once charged, seconds it throws anyone who steps on (0: only those on it when it went)." },
			{ name = "Cooldown", type = "number", default = 0, help = "Seconds it rests after throwing (0: never rests)." },
			{ name = "Height", type = "number", help = "With no Curve1/Curve2: studs the arc rises over the higher end (a third of the distance, at least 8)." },
			{ name = "LaunchSound", type = "string", help = "A sound asset id for the throw (the jump_pad sound otherwise)." },
		},
	},
	{
		name = "Trigger",
		label = "Trigger (volume that runs code)",
		help = "A box that does something while someone is in it: its Behavior's OnEnter / OnStay / OnLeave (server, and client for the player's own screen), and built in a hazard's hurt and a message. Invisible in play. Players by default; NPCs too with TriggerFor.",
		system = "TriggerServer",
		classes = { "BasePart" },
		behavior = true,
		attributes = {
			{ name = "TriggerFor", type = "string", options = { "players", "npcs", "all" }, default = "players",
				help = "Who sets it off." },
			{ name = "TriggerEnabled", type = "boolean", help = "false: nothing happens -- a script can switch it on later." },
			{ name = "TriggerOnce", type = "boolean", help = "true: the first one in sets it off, then it is spent until the map reloads." },
			{ name = "HurtPerSecond", type = "number", help = "A hazard: health taken each second inside (whole points)." },
			{ name = "HurtCause", type = "string", help = "What it says killed them: \"radiation\", \"acid\" (\"hazard\" when left out)." },
			{ name = "TriggerMessage", type = "string", help = "Told to a player as they come in." },
			{ name = "TriggerVisible", type = "boolean", help = "true: keep its look in play (glowing goo). Otherwise it is invisible." },
			{ name = "NeedsPower", type = "boolean", help = "Does nothing while its power grid is off: a laser fence, an electrified floor." },
			{ name = "PowerGrid", type = "string", help = "The power grid it is on, when not its region's." },
		},
	},
	{
		name = "Mover",
		label = "Mover (lift, platform, door)",
		help = "Moves on a path from where it was placed: there and back for ever (loop), between two ends when used or called (toggle: doors, lifts), or turning in place (spin). The same on every screen, and players standing on it are carried. Toggle movers are Usable unless MoverUse is false.",
		system = "MoverServer",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "MoverMode", type = "string", options = { "loop", "toggle", "spin" }, default = "loop",
				help = "loop: there and back for ever. toggle: sits at an end until used or called. spin: turns round its own up axis." },
			{ name = "MoverOffset", type = "vector", default = Vector3.new(0, 10, 0),
				help = "Where the far end is, studs, in its own space: 0, 10, 0 is ten studs up its own up. A sliding door: its width sideways." },
			{ name = "MoverTurn", type = "vector", help = "Degrees it turns at the far end, about its pivot: 0, 90, 0 swings a door a quarter turn. Put a Model's pivot on the hinge." },
			{ name = "MoverTime", type = "number", default = 3, help = "Seconds from one end to the other." },
			{ name = "MoverWait", type = "number", help = "loop: seconds held at each end (1)." },
			{ name = "MoverSpin", type = "number", help = "spin: degrees per second (30)." },
			{ name = "MoverEase", type = "boolean", help = "false: a constant speed; otherwise it eases in and out." },
			{ name = "MoverUse", type = "boolean", help = "toggle: false is not Usable itself -- only call buttons or a script move it." },
			{ name = "MoverVerbs", type = "string", help = "toggle: the prompt's verb out, then back: \"Open,Close\" (when left out), \"Raise,Lower\"." },
			{ name = "MoverLocked", type = "boolean", help = "toggle: locked -- it does not open. With MoverUnlockSide, a press from that side unlocks it (then it opens from both)." },
			{ name = "MoverUnlockSide", type = "string", options = { "front", "back" },
				help = "The side it can be unlocked from (Dev Tools' Lock button sets it from where the camera is). Left out: only a MoverUnlock button or a script unlocks it." },
			{ name = "MoverLockedText", type = "string", help = "What a press from the locked side is told (\"Locked -- it opens from the other side\")." },
			{ name = "SaveState", type = "boolean", help = "toggle: the world's save keeps the end it was left at -- a door left open stays open -- and whether it is locked." },
			{ name = "SaveId", type = "string", help = "With SaveState: the name it is kept under (where it is in the world when left out)." },
			{ name = "NeedsPower", type = "boolean", help = "Stops where it is while its power grid is off, and carries on when it is back; a toggle mover refuses to be used (\"No power\")." },
			{ name = "PowerGrid", type = "string", help = "The power grid it is on, when not its region's." },
			{ name = "MoverSounds", type = "boolean", help = "false: no door sounds at all." },
			{ name = "MoverSoundOpen", type = "string", help = "toggle: a SoundKeys key played as it starts to open (door_open; \"none\" for silence)." },
			{ name = "MoverSoundClose", type = "string", help = "toggle: played as it starts to close (door_close)." },
			{ name = "MoverSoundShut", type = "string", help = "toggle: played as it finishes closing (door_shut)." },
			{ name = "MoverSoundLocked", type = "string", help = "toggle: played when a use is refused -- locked, no keycard, no power (door_locked)." },
			{ name = "MoverSoundUnlock", type = "string", help = "toggle: played when it is unlocked (door_unlock); MoverSoundLock when locked (door_lock)." },
			{ name = "MoverSoundStop", type = "string", help = "Played whenever it arrives at either end (none when left out): a lift's clunk." },
		},
	},
	{
		name = "PowerBreaker",
		label = "Power breaker (switch)",
		help = "A switch on a power grid: every breaker on a grid must be on for it to have power. Usable: a press throws it; while PowerBroken a press repairs it with PowerRepair's items. Its grid is its region's Power_Grid, or PowerGrid. Kept in the world's save.",
		system = "PowerServer",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "PowerGrid", type = "string", help = "The grid it switches (its region's when left out)." },
			{ name = "PowerOn", type = "boolean", default = true, help = "On (closed). false: the grid is cut." },
			{ name = "PowerBroken", type = "boolean", help = "Broken: the grid is cut until it is repaired." },
			{ name = "PowerRepair", type = "string", help = "What mends it, used up: \"Fuse\", \"Wire x2, Tape\". Left out, only a script mends it." },
			{ name = "PowerVerbs", type = "string", help = "The prompt when off, then on: \"Switch on,Switch off\"." },
			{ name = "PowerUse", type = "boolean", help = "false: not Usable -- only a script throws it." },
			{ name = "UseLabel", type = "string", help = "What it is called in the prompt." },
			{ name = "SaveId", type = "string", help = "The name its state is kept under (where it is in the world when left out)." },
		},
	},
	{
		name = "PowerSource",
		label = "Power source (generator)",
		help = "A generator on a power grid: a grid with any sources has power while at least one is running (and every breaker is on). A grid with none is fed from outside. Usable: a press starts or stops it; while PowerBroken a press repairs it with PowerRepair's items. Kept in the world's save.",
		system = "PowerServer",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "PowerGrid", type = "string", help = "The grid it feeds (its region's when left out)." },
			{ name = "PowerOn", type = "boolean", default = true, help = "Running. false: stopped." },
			{ name = "PowerBroken", type = "boolean", help = "Broken: it feeds nothing until repaired." },
			{ name = "PowerRepair", type = "string", help = "What mends it, used up: \"Fuse\", \"Scrap Metal x3\"." },
			{ name = "PowerVerbs", type = "string", help = "The prompt when stopped, then running: \"Start,Stop\"." },
			{ name = "PowerUse", type = "boolean", help = "false: not Usable -- only a script starts it." },
			{ name = "UseLabel", type = "string", help = "What it is called in the prompt." },
			{ name = "SaveId", type = "string", help = "The name its state is kept under (where it is in the world when left out)." },
		},
	},
	{
		name = "EmergencyLight",
		label = "Emergency light",
		help = "Its lights come on when its power grid goes off, and go out when the power is back: the red lamps of a blackout. (Every other light on a grid simply goes out; PowerIgnore = true on one keeps it as it is.)",
		system = "PowerServer",
		classes = { "Light", "BasePart", "Model" },
		attributes = {
			{ name = "PowerGrid", type = "string", help = "The grid it watches (its region's when left out)." },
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

	-- ENGINEERS (EngineerServer; docs/CLASSES.md)
	{
		name = "DroneRoute",
		label = "Drone route point",
		help = "A point on the drones' road. Points within sv_drone_linkrange that can see each other join up; drones fly them by A* when something is in the way.",
		system = "EngineerServer",
		classes = { "BasePart" },
		attributes = {
			{ name = "Links", type = "string", default = "", help = "Names of other route points to join, whatever the distance: \"RouteA, RouteB\"." },
			{ name = "LinkRange", type = "number", default = 0, help = "Studs this point joins others within; 0 for sv_drone_linkrange." },
			{ name = "NoAutoLink", type = "boolean", default = false, help = "Joined only by Links, never by distance." },
		},
	},
	{
		name = "DroneDepot",
		label = "Drone depot (materials store)",
		help = "The base's store of building materials. Players put materials in with E; engineers' drones take a turret's cost from the nearest one that has it.",
		system = "EngineerServer",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Materials", type = "number", default = 0, help = "What it holds now." },
			{ name = "DepotAccepts", type = "string", default = "", help = "What it takes and what each is worth: \"ScrapMetal=1, Wire=2\". Empty: every item with material = n." },
		},
	},
	{
		name = "DroneStation",
		label = "Drone station",
		help = "Where drones live. A map's (no Owner) has Drones drones and serves the map's turret sites; an engineer's has as many as their gear's drones.",
		system = "EngineerServer",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Drones", type = "number", default = 1, help = "How many drones a map station has." },
		},
	},
	{
		name = "TurretSite",
		label = "Turret site",
		help = "Where drones build a turret, paid for from a depot. The turret shoots hostile NPCs, never players.",
		system = "EngineerServer",
		classes = { "BasePart", "Model" },
		attributes = {
			{ name = "Cost", type = "number", default = 5, help = "Materials it takes from a depot; 0 for sv_turret_cost." },
			{ name = "BuildTime", type = "number", default = 6, help = "Seconds a drone takes to build it." },
			{ name = "Weapon", type = "string", default = "", help = "A weapon module the turret fires; empty for a light built-in gun." },
			{ name = "TurretModel", type = "string", default = "", help = "A Model at the ReplicatedStorage root to build instead of the plain turret." },
			{ name = "TurretBuilt", type = "boolean", default = false, help = "Starts with its turret standing." },
		},
	},
}
