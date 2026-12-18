-- Entropy Station's ARMOUR SETS (ReplicatedStorage.GlacierModules.ArmorSets; docs/CLASSES.md).
-- Each set's bonus counts only with EVERY piece on -- two of three gives
-- the two pieces' own bonuses and nothing more. A piece says which set it
-- is in too (gear.set); a set's pieces are both. One per class, head, body
-- and legs; the accessory slot is free for anything.
return {
	Brawler = {
		name = "Brawler",
		pieces = { "BrawlerHelmet", "BrawlerVest", "BrawlerGreaves" },
		bonuses = { melee = { damage = 0.15, speed = 0.15 } },
		description = "Melee: +15% damage and swings 15% faster.",
	},
	Marksman = {
		name = "Marksman",
		pieces = { "MarksmanGoggles", "MarksmanCoat", "MarksmanTrousers" },
		bonuses = { ranged = { damage = 0.15, speed = 0.10 } },
		description = "Ranged: +15% damage and fires 10% faster.",
	},
	Infiltrator = {
		name = "Infiltrator",
		pieces = { "RogueHood", "InfiltratorJacket", "InfiltratorBoots" },
		bonuses = { rogue = { stealthRegen = 1, stealthStrike = 0.5 } },
		description = "Rogue: stealth fills twice as fast; stealth strikes hit 50% harder.",
	},
	FieldMedic = {
		name = "Field Medic",
		pieces = { "MedicCap", "MedicScrubs", "MedicTrousers" },
		bonuses = { healer = { heal = 0.5, speed = 0.15 } },
		description = "Healer: bolts mend 50% more and fire 15% faster.",
	},
	Technician = {
		name = "Technician",
		pieces = { "TechnicianHardhat", "TechnicianOveralls", "EngineerToolbelt" },
		bonuses = { engineer = { drones = 1, turrets = 1, buildSpeed = 0.5 } },
		description = "Engineer: one more drone, one more turret, builds 50% faster.",
	},
}
