-- ModuleScript: ReplicatedStorage.GlacierModules.NPCKindFields
--
-- WHAT A MAPPER CAN CHANGE ABOUT A KIND OF NPC, as data and nothing else: read
-- by the engine (NPCServer, which lays it over the kind's definition when one
-- spawns) and by Glacier Dev Tools' NPCs tab, which draws its editor from this
-- list -- so a field added here shows up in the plugin without the plugin
-- changing. No requires, no side effects: the plugin requires a copy of it.
--
-- A KIND'S SETTINGS are a Configuration named after the kind ("soldier"),
-- every field an attribute on it. A field left out is the kind's own, as its
-- pack defined it. Where they live:
--
--   ServerStorage.NPCKinds/<kind>    the place's own -- wins over a pack's
--   <Pack>/NPCs/<kind>               a pack's, installed with it (PackServer
--                                    puts it in ServerStorage.NPCKinds unless
--                                    the place has its own for that kind)
--
-- Each field: attr (the attribute), type, group, label, help, and `def`: the
-- definition field it replaces (docs/NPC.md, the DEFAULTS in NPCServer) --
-- or, for the look, `look`: its key in the definition's `look` table.
-- Types:
--   "number"   a number
--   "boolean"  true / false
--   "string"   text
--   "list"     text, comma separated: "USP, Glock"
--   "ids"      asset ids, comma separated; one is picked at random per NPC
--              where the field says so (variety: three shirts, one each)
--   "colors"   colours, `;` between them: "#8d5524; 255, 219, 172"; one at
--              random per NPC

return {
	FOLDER = "NPCKinds",     -- ServerStorage.<this>: the place's own
	PACK_FOLDER = "NPCs",    -- <Pack>.<this>: a pack's

	groups = {
		{ name = "Look", help = "How it looks: clothes, face, hair and hats by asset id, skin by colour. Put on as a player's avatar is, so it looks the same to everyone. Where a field takes several, each NPC gets one at random." },
		{ name = "Targets", help = "Who it fights. Players, and the NPC factions it hunts; an NPC of its own kind or faction is always a friend." },
		{ name = "Fighting", help = "How tough it is and how well it fights." },
		{ name = "Moving", help = "How fast it goes and how far it looks and strays." },
		{ name = "Mind", help = "What it does: a behaviour module -- a pack's Behaviors folder, installed to ServerStorage.NPCBehaviors -- that makes its choices. Empty: one named after the kind, else the engine's own mind." },
	},

	fields = {
		-- MIND
		{ attr = "Behavior", type = "string", group = "Mind", label = "Behaviour", def = "behavior",
			help = "The behaviour module it runs, by name (ServerStorage.NPCBehaviors). Empty: one named after the kind, if there is one; else the engine's own." },
		{ attr = "BaseKind", type = "string", group = "Mind", label = "Made from",
			help = "For a kind no script defines (one made in Dev Tools): the kind it starts as a copy of -- zed, soldier, zombie... -- before its own settings go over it. Ignored for a kind a script defines." },

		-- LOOK
		{ attr = "DisplayName", type = "string", group = "Look", label = "Display name", def = "displayName",
			help = "Its name over its head and in the kill feed." },
		{ attr = "Rig", type = "string", group = "Look", label = "Body model", def = "rig",
			help = "A body model of its own, by name: ServerStorage.NPCRigs (a pack's NPCs/Rigs folder). Person-shaped (R6) or any shape -- the NPCs tab's Make a kind from a model rigs one. It is worn as it is: the clothes and avatar fields below are not put on it. Empty: the players' body." },
		{ attr = "AvatarUserId", type = "ids", look = "avatar", group = "Look", label = "Avatar of user",
			help = "Wear a Roblox user's whole avatar (their user id; several: one each). The fields below go on top of it." },
		{ attr = "Shirt", type = "ids", look = "shirt", group = "Look", label = "Shirt",
			help = "Shirt asset ids; several: one each." },
		{ attr = "Pants", type = "ids", look = "pants", group = "Look", label = "Pants",
			help = "Pants asset ids; several: one each." },
		{ attr = "TShirt", type = "ids", look = "tshirt", group = "Look", label = "T-shirt",
			help = "T-shirt (graphic) asset ids; several: one each." },
		{ attr = "Face", type = "ids", look = "face", group = "Look", label = "Face",
			help = "Face asset ids, from the catalog; several: one each." },
		{ attr = "FacePicture", type = "ids", look = "picture", group = "Look", label = "Face picture",
			help = "A picture of your own as its face (an uploaded image's id), over the one above; several: one each. The zombies' are in assets/faces, their ids in GlacierModules.FaceImages." },
		{ attr = "EyeColor", type = "colors", look = "eyes", group = "Look", label = "Glowing eyes",
			swatches = { "#ff961e", "#ffc21a", "#ff2a1a", "#46ff5a", "#3aa0ff", "#b45cff", "#ffffff" }, start = "#ff961e",
			help = "Its eyes glow this colour, in the dark too, until it dies; several, `;` between: one each. Empty: they don't." },
		{ attr = "Hair", type = "ids", look = "hair", group = "Look", label = "Hair",
			help = "Hair accessory ids; several: one each." },
		{ attr = "Accessories", type = "ids", look = "accessories", group = "Look", label = "Accessories",
			help = "Hats, glasses, backpacks: accessory ids, ALL worn." },
		{ attr = "SkinColor", type = "colors", look = "skin", group = "Look", label = "Skin colour",
			help = "Head, arms and legs (and the torso, under the shirt); several, `;` between: one each." },

		-- TARGETS
		{ attr = "TargetPlayers", type = "boolean", group = "Targets", label = "Fights players", def = "hostile",
			help = "false: leaves players be unless one hurts it." },
		{ attr = "Faction", type = "string", group = "Targets", label = "Faction", def = "faction",
			help = "What it is to other NPCs: human, zombie, or a name of your own. Its own faction are friends." },
		{ attr = "TargetFactions", type = "list", group = "Targets", label = "Hunts factions", def = "hunts",
			help = "NPC factions it fights on sight, as it does players: \"zombie\", \"human, zombie\". \"all\": every NPC not of its faction. \"none\": no NPC. Left out with Faction changed: what that faction hunts." },
		{ attr = "Team", type = "string", group = "Targets", label = "Friendly team", def = "team",
			help = "A Team whose players are its friends." },

		-- FIGHTING
		{ attr = "Health", type = "number", group = "Fighting", label = "Health", def = "health",
			help = "Its health (a player has 100)." },
		{ attr = "Armor", type = "number", group = "Fighting", label = "Armour", def = "armor",
			help = "Kevlar, 0-100, as a player's." },
		{ attr = "Weapons", type = "list", group = "Fighting", label = "Weapons", def = "weapons",
			help = "Weapon classes; each NPC carries one at random. \"none\": unarmed (it uses its melee)." },
		{ attr = "Carry", type = "list", group = "Fighting", label = "Worn on the body", def = "carry",
			help = "Guns it wears but doesn't hold: on its back, a pistol on its hip, as a player's holsters. Empty: a pistol from its weapons when it holds a long gun. \"none\": nothing." },
		{ attr = "Spread", type = "number", group = "Fighting", label = "Accuracy (aim error)", def = "spread",
			help = "Degrees of aim error once it has settled on a still target. Lower is deadlier: 1 sharp, 2.5 average, 5 poor." },
		{ attr = "TrackLag", type = "number", group = "Fighting", label = "Tracking lag", def = "trackLag",
			help = "Seconds its aim trails a moving target: the aim error grows with how fast the target crosses its view. 0 never misses for movement; 0.12 a sprinter close up is hard to hit; one coming straight at it is easy whatever this is." },
		{ attr = "SwitchSpread", type = "number", group = "Fighting", label = "Target switch", def = "switchSpread",
			help = "Firing, and switching to a new target, the spray carries over: a quick swing onto it and no fresh reaction, its aim error for a moment times 1 + this. 0.5 a slight loss; a fresh sighting is 1.2." },
		{ attr = "Reaction", type = "number", group = "Fighting", label = "Reaction", def = "reaction",
			help = "Seconds from spotting you to its first shot." },
		{ attr = "HeadshotChance", type = "number", group = "Fighting", label = "Headshot chance", def = "headshotChance",
			help = "0-1: how often it aims for the head." },
		{ attr = "DamageScale", type = "number", group = "Fighting", label = "Strength (gun)", def = "damageScale",
			help = "Its gun's damage, times this: 1 as a player's, 0.5 half." },
		{ attr = "NPCDamageScale", type = "number", group = "Fighting", label = "Strength (vs NPCs)", def = "npcDamageScale",
			help = "Its gun's damage against other NPCs (a zed), times this. Left out: as Strength (gun)." },
		{ attr = "KiteRange", type = "number", group = "Fighting", label = "Back off from rushers", def = "kiteRange",
			help = "Studs: armed, with something that fights at arm's length (a zed) closer than this, it backs off from it at a run, still firing, the way with the most room. 0 never." },
		{ attr = "MeleeDamage", type = "number", group = "Fighting", label = "Strength (melee)", def = "melee",
			help = "Damage of a blow at arm's length (unarmed, or a kind that fights so)." },

		-- MOVING
		{ attr = "WalkSpeed", type = "number", group = "Moving", label = "Walk speed", def = "walkSpeed",
			help = "Studs a second, roaming and searching (a player walks 10, runs 16)." },
		{ attr = "RunSpeed", type = "number", group = "Moving", label = "Run speed", def = "runSpeed",
			help = "Studs a second, chasing." },
		{ attr = "SprintSpeed", type = "number", group = "Moving", label = "Sprint speed", def = "sprintSpeed",
			help = "Studs a second, breaking off for cover." },
		{ attr = "Sight", type = "number", group = "Moving", label = "Sight", def = "sight",
			help = "Studs it can see a standing player at." },
		{ attr = "Hearing", type = "number", group = "Moving", label = "Hearing", def = "hearing",
			help = "Studs it hears a running player's footsteps at." },
		{ attr = "Roam", type = "number", group = "Moving", label = "Roam", def = "roam",
			help = "Studs from its spawn it strolls; 0 stands guard. A spawner's own Roam wins." },
		{ attr = "Leash", type = "number", group = "Moving", label = "Leash", def = "leash",
			help = "Studs from its spawn it strays out of a fight. A spawner's own Leash wins." },
	},
}
